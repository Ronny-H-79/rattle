# One proved Rattle function, called from Rust

An ordinary Cargo project (`Cargo.toml`, `src/main.rs`) that calls one
function written in Rattle, with a contract Rattle proves:
`span_length(low, high)` returns `high - low` whenever `low ≤ high`. The
Rattle side is the small library in [`rattle/`](rattle/src/lib.rt); the Rust
side checks `low ≤ high` itself and refuses the call otherwise.

Build, prove and run it with the one command (needs a published Rattle —
see [Calling a proved Rattle function from Rust](../../docs/RUST.md)):

```sh
./run.sh
```

```text
span_length(3, 10) = Some(7)
span_length(10, 3) = None (refused: low > high, Rattle not called)
```

Plain `cargo run` does not work here: it fails at link time with
`undefined symbol: span_length`, because nothing passes the exports object
to the linker. `run.sh` builds the Rust image against that object and
joins the Rattle library into it afterwards. Running that unjoined image
alone (`build/image`) segfaults before `main`; run the joined program
(`build/app`), which is what `run.sh` does. The [docs page](../../docs/RUST.md)
says what is proved, what the Rust side has to promise, how a wrong argument
is refused at the border, and what was awkward on the way.
