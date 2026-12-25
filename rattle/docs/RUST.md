# Calling a proved Rattle function from Rust

Hardly anyone rewrites a whole project to try Rattle. This page shows the
smaller step: an ordinary Rust program keeps doing everything it did, and
calls one function written in Rattle, with a contract that Rattle proves.
The working example is [`rattle/examples/rust`](../examples/rust/README.md).
The low-level rules behind it are in the [FFI README](../compiler/backend/abi/ffi/README.md).

## The one command

```sh
cd rattle/examples/rust
./run.sh
```

It needs a [published Rattle](FIRST-PROOF.md) on Linux x86-64 with AVX2,
Bash and Python 3.11 or later — the prerequisites
[FIRST-PROOF.md](FIRST-PROOF.md) lists, because `cargo-rattle` is a Python
script — the compiler package with `cargo-rattle`, `rattle` and `std/` in
one folder. `run.sh`
takes that folder from `$RATTLE_HOME`; without it, the script looks in
`~/.rattle/current`, in the folder `rattle` or `cargo-rattle` on `PATH`
points into (symlinks resolved, so an unpacked release put on `PATH` as
[FIRST-PROOF.md](FIRST-PROOF.md) describes counts), and in
`~/.rattle/rattle-x86_64-linux` and `~/.rattle` itself. It needs `cargo`
and `rustc` on `PATH`. It then, in order:

1. proves the Rattle library (`cargo-rattle prove --lib`),
2. builds it without proofs (`cargo-rattle build --lib`),
3. asks the compiler for an ELF object naming its exports (`rattle imports`),
4. builds the Rust program against that object (`cargo build`),
5. joins the Rattle library into the Rust image (`rattle link --unproved`)
   and runs the joined program.

The last lines of a real run are:

```text
span_length(3, 10) = Some(7)
span_length(10, 3) = None (refused: low > high, Rattle not called)
```

## What is proved

The Rattle function, in [`rattle/src/lib.rt`](../examples/rust/rattle/src/lib.rt),
is the whole of the Rattle side:

```rattle
#[unsafe(no_mangle)]
#[total]
pub extern "C" fn span_length(low: u32, high: u32) -> u32
    requires { low ≤ high }
    ensures { result ≡ high - low }
{
    high - low
}
```

Step 1 checks this contract for every `low ≤ high`: as `#[total]`
promises, the function does not panic and always ends, and its result is
`high - low`. As with every proof here, that rests on the checker being
right and on the proof kit of the published package, which `prove` checks
file by file; it also says nothing about whether `high - low` is the span a
caller meant. Read the contract, not just the verdict.

One limit belongs here rather than in the fine print: step 1 proves a
library alone, and `cargo-rattle prove` says so itself — some checks run
only on a whole program, so a library's contracts are normally relied on
through a program that is proved. Here there never is a proved program,
because the caller is Rust and the joined program carries no verdict (see
below). So the checks that run only on a whole program have not run for
this function either. The contract above is checked; it is not checked in
every way a proved whole program would be. Anyone who takes this example
as a template for a larger function should read its verdict with that
limit in mind, not as a complete checking of everything a whole program
would get.

## What the Rust side has to promise

Nothing checks the Rust side, and no verdict covers the joined program: a
program that foreign code calls needs `proved = False` under Bazel, which is
the same fact as `rattle link --unproved` here. So the Rust side carries
these promises by hand:

- the arguments meet the contract's `requires` (`low ≤ high`) — the wrapper
  in [`src/main.rs`](../examples/rust/src/main.rs) checks exactly this, and
- the declaration matches the export: an `extern "C"` function
  `span_length(u32, u32) -> u32`. A declaration that disagrees with the
  Rattle signature is not compared with anything; it is simply undefined
  behaviour, as with any hand-written `extern` block.

Meeting those two is not enough. A call into Rattle also has to keep the
shape the interface assumes, as
[the FFI README](../compiler/backend/abi/ffi/README.md#calls-from-foreign-code)
lists it:

- it must not come from a signal handler;
- it has to return on the thread that made it, and nothing may unwind or
  `longjmp` past it;
- it must not happen before the library has started: a call from
  `.preinit_array`, `.init` or an early shared-object constructor
  [panics](../compiler/backend/abi/ffi/README.md#a-library), because the
  library starts first among the constructors in its image's
  `.init_array` and not before; and
- foreign code must keep the default float mode (round to nearest, with
  subnormals and no traps), which nothing checks either, as
  [“What is proved”](../compiler/backend/abi/ffi/README.md#what-is-proved)
  says. This function works on integers, but changing the float mode is
  still breaking an interface condition for the Rattle code it calls into.

A caller that registers `span_length` in a signal handler, with `low ≤ high`
and the right declaration, breaks the first of these while keeping both of
the wrapper's own promises. This example holds the shape promises by
construction: `main` calls the wrapper on its own thread, after startup,
and the call returns there. It also keeps the argument promises narrow on
purpose: the arguments are plain `u32`s, so there are no pointers, lengths
or lifetimes to keep valid across the border. A function that takes a
slice adds the usual FFI promises on top, and one of them is easy to miss:
a slice parameter is two C parameters, its address and its length, so the
Rust side must declare two as well (a struct holding both can be passed
differently) — [the FFI README](../compiler/backend/abi/ffi/README.md#c)
says so. Declaring a single `&[u8]` in Rust gets the call shape wrong
before any argument value is even considered. Each of these promises is
the caller's to keep.

## How a wrong argument is refused

Rattle checks no `requires` at run time, so the refusal is the Rust
wrapper's own doing. `span_length` in `main.rs` is the only caller of the
foreign function, and it does not call at all when `low > high`:

```rust
fn span_length(low: u32, high: u32) -> Option<u32> {
    if low > high {
        return None;
    }
    Some(unsafe { span_length_ffi(low, high) })
}
```

`span_length(10, 3)` therefore returns `None` without crossing the border,
and `main` asserts exactly that. Calling the raw foreign function with
`low > high` instead would leave the contract: the proof says nothing about
such a call, and the result is not specified. The example never makes it.

## What was awkward

Each of these cost a step by hand, and each wants an issue of its own:

- A library build emits a compiler object (`.rto`), not an ELF object or an
  archive a linker takes. Step 3 (`rattle imports`) exists to bridge that;
  without it, there is nothing for Rust to link against.
- Plain `cargo run` does not produce the runnable program; it fails at
  link time, before any image exists: `rust-lld: error: undefined symbol:
  span_length`, because nothing passes `build/imports.o` to the linker
  (there is no `build.rs` or `.cargo/config` handing it over). The image
  `run.sh` builds — with the exports object passed by `-C link-arg` through
  `CARGO_ENCODED_RUSTFLAGS` — is the one that segfaults when run on its own,
  before `main` (exit 139 in a probe). `run.sh` copies that image out of its
  pinned target folder and joins the library into it afterwards; the joined
  program is `build/app`.
- The join step needs the standard library's objects listed by hand
  (`std/core.rto`, …, `std/std.rto`). Nothing derives that list from the
  library's own dependencies for you.
- Proving and building are separate commands, and the build says "nothing
  was proved" even immediately after a successful `prove`. The order of the
  two steps is `run.sh`'s to keep.
- The Rust declaration of the export is written by hand. There is a
  generated C header for it — `cbindgen` in `stack/` writes one from a
  crate's `extern "C"` exports — but no generated Rust declaration, and this
  example does not check its hand-written declaration against the header,
  so a wrong signature is found, if at all, as a crash.
- The joined program has no verdict: `link --unproved` is required, however
  small the foreign side is. The proof covers the Rattle function's
  contract, not the Rust program that calls it or the file they are joined
  into.

The C version of the same join — a C `main` calling a Rattle library — is
tested under Bazel in [`rattle/tests/ffi/library`](../tests/ffi/library/BUILD.bazel).
