# Everyday functions

How much of everyday code does Rattle prove when nobody writes a proof? This folder is the beginning of an answer for [#458](https://github.com/rattle-foundation/rattle/issues/458): the first ten of a hundred functions that are in every program. Nothing here runs them yet.

`functions/NAME/` holds `lib.rt`, the function with its contract, the contract in words and one line on what it is for; `wrong.rt`, the same contract with a mistake in the body that a tired person could make; and `specs.antt` where the contract needs a word that Rattle doesn't have. `examples.json` has one call for each function on which the two bodies give different answers.

A contract is written before the prover runs on its function. After that it changes only if it says the wrong thing, never because it isn't proved, and each change is listed here with its reason.

| Function | What it is for |
|---|---|
| [`clamp`](functions/clamp/lib.rt) | Keeps a value between two limits |
| [`count_words`](functions/count_words/lib.rt) | Counts the words of a text |
| [`day_of_year`](functions/day_of_year/lib.rt) | The place of a date in its year, from 1 to 366 |
| [`has_digit`](functions/has_digit/lib.rt) | Whether a password has a digit in it |
| [`largest`](functions/largest/lib.rt) | The largest number of a list |
| [`merge`](functions/merge/lib.rt) | Makes one sorted list out of two |
| [`parse_number`](functions/parse_number/lib.rt) | Reads the number that somebody typed into a field |
| [`reverse_text`](functions/reverse_text/lib.rt) | Turns a text round, character by character |
| [`to_clock`](functions/to_clock/lib.rt) | Turns seconds into hours, minutes and seconds |
| [`transfer`](functions/transfer/lib.rt) | Moves an amount from one account to another |
