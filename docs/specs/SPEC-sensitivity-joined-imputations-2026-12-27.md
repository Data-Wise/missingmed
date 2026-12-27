# SPEC: `sensitivity_mnar()` stops on joined imputations

| | |
|---|---|
| **Date** | 2026-12-27 |
| **Status** | APPROVED by the author 2026-12-27 (draft 3, after two adversarial reviews; section 8). Implemented on `fix/sensitivity-joined`. |
| **Target** | 0.12.3 (a result that can be silently wrong becomes an error; no other result changes) |
| **Size** | S |

## 1. Problem

For a model with `X:M` and a 0/1 treatment, 0.12.2 recommends imputing each arm
separately and joining the results with `mice::rbind()`. `run()`, `pool()` and
`infer()` work on the joined object. `sensitivity_mnar()` does not: it imputes again
from the settings stored in the object (`.mnar_reimpute()`), and the joined object
stores only the first part's settings. `mice` drops the treatment there, because it is
constant within an arm:

```text
predictorMatrix["M", ]   X C M Y
ordinary                 1 1 0 1
joined by arm            0 1 0 1
```

So every rung imputes all rows together, without the treatment. At `delta = 0` the
curve should agree with the main analysis, and it does not:

| Imputations | Indirect effect, main analysis | At `delta = 0` |
|---|---|---|
| ordinary | 0.856 | 0.861 |
| joined by arm | 0.883 | 0.704 |
| treated arm imputed, complete control arm joined as a data frame | 0.627 | 0.453 |

One data set per row, 400 rows, 50 imputations, mice 3.19.0. The data are
`M = .8X + .5C + e` and `Y = .3M + .2X + .6XM + .3C + e`. In the review's simulation of
210 data sets joined by arm the means were 1.098 and 0.991. There is no error or warning.

## 2. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | Stop with an error, not a warning. | The curve can be badly wrong, and nothing in the output shows it. |
| D2 | Recognize a join from the object's `call`. `mice` turns it into a list with one entry per step; a join adds `rbind.mids.mids` (two imputed objects) or `rbind.mids` (an imputed object and a data frame). | It survived a second join, `filter()`, `Reduce()`, `do.call()` and `saveRDS()`. mice 3.18.0, the minimum, uses the same names (read in its source, not run). |
| D3 | Refuse **every** join of two imputed objects, not only joins by treatment. | Only the first part's settings are stored. Joined by a covariate, the review found 0.90 against 0.91 when the effect is the same in both parts, but 0.61 against 0.35 when it differs. missingmed cannot tell which case it has. |
| D4 | Refuse a join with a **data frame** too. | Changed after review: the first draft allowed it, and the third row of the table shows that it is just as wrong. |
| D5 | Do not test for a treatment missing from `predictorMatrix`. | An ordinary object can leave it out on purpose. Imputing again then repeats what the user chose. |
| D6 | Do not add a second test on `loggedEvents`. | It finds joins by treatment, but misses a join of two halves, and D2 with D4 already covers every case it found. |
| D7 | No support for a sensitivity analysis by arm in this change. | It needs the separate objects, so a new way to pass them in. See section 6. |

The author confirmed D3 and D4. They also refuse some joins that would have been nearly
right, such as one complete row added to an imputed object.

## 3. Behavior

A check beside the `maxit = 0` check in `sensitivity_mnar()`, before any imputation. It
covers every engine, `type`, `delta` and `ums`.

```text
The supplied `mids` was joined with mice::rbind(). sensitivity_mnar() imputes again and
cannot repeat the separate imputations, so its results can be wrong, also at delta = 0.
Impute all rows in one mice() call, with an imputation model that allows for the
differences between the parts. If the outcome model has an X:M term and the mediator has
missing values, missingmed has no valid way yet; see vignette("imputation").
```

The check is a small helper. `run()`, `pool()` and `infer()` do not use it.

```r
.mnar_is_joined <- function(mids) {
  steps <- mids$call
  is.list(steps) && any(vapply(steps, function(e) {
    is.call(e) && is.name(e[[1L]]) &&
      as.character(e[[1L]]) %in% c("rbind.mids.mids", "rbind.mids")
  }, logical(1)))
}
```

`is.name()` is needed: with `do.call(mice::mice, ...)` the first element of the call is a
function, and `as.character()` on it stops with "cannot coerce type 'closure'". An
ordinary object has a single call, not a list, so it returns `FALSE`.

`mice::mice.mids(x, newdata =, maxit = 0)` leaves the same mark and is refused too.

### Known gaps

- `mice::cbind(other, joined)`, with the joined object second, loses the mark. It ran
  without an error: 0.895 in the main analysis, 0.715 at `delta = 0`. The other order
  keeps the mark.
- `ibind(ordinary, joined)` loses it in the same way.
- `mice::mice.mids(joined)`, which runs more iterations, replaces the `call`. It also
  damages the object itself, because the extra iterations impute without the split: the
  main analysis went from 0.895 to 0.715. So this is a problem for `run()` too, and only
  the documentation can prevent it.
- A `call` that was removed or rebuilt by hand.

The reviews found no cheap and precise test for these.

`filter()` on an ordinary object leaves no mark. The rows left are then imputed again
on their own, which can change the result (0.79 against 1.33 in the review, where the
effect differed between the groups). This is not a join, and the new imputation may be
the better one for a subgroup, so the help page explains it and there is no error.

`mice::as.mids()` on completed data is already refused, because its `maxit` is 0.

## 4. Tests

Groups 1 to 3 must fail without the check. All match the new message, not only "an
error": some of these objects already fail for another reason.

1. Joined by treatment: `type = "mc"` and `"mbco"`; `delta`, and `ums` with the glm
   engine; the glm and lavaan engines.
2. Joined by a covariate; joined twice, with nested calls, because
   `mice::rbind(a, b, c)` silently drops `c`; joined then filtered; an imputed arm and a
   complete arm given as a data frame; arms made with `do.call(mice::mice, ...)`.
3. No imputation runs before the error (mock `.mnar_reimpute()`).
4. Not refused: an ordinary object, `ibind()`, and `futuremice()` where its packages are
   installed; an ordinary object made with `do.call(mice::mice, ...)`. The helper returns
   `FALSE`, without an error, for a `call` that is `NULL`, a name, a function or a nested
   list.
5. The joined object still works in `run()`, `pool()` and `infer()`, both types.
6. Replay: for an ordinary object with its own seed, the indirect effect at `delta = 0`
   agrees with the main analysis. Do this also for a complete `M` with `XM` as an
   ordinary column and `target = "Y"` (0.798 in both).

Groups 1 and 2 call `mice::rbind()` itself, so they fail if a later mice names the step
differently.

## 5. Documentation

- `?sensitivity_mnar` (Limitations), `sensitivity-mnar.Rmd` and `imputation.Rmd`:
  replace "there is no error" with "it stops with an error", include joins with a data
  frame, and add the `cbind()` and `filter()` gaps to the help page.
- `imputation.Rmd`: when only `Y` is missing, recommend `XM` as an ordinary column with
  `sensitivity_mnar(target = "Y")`, because that works. The default target is the
  mediator, and stops with "has no missing values". Warn not to continue a joined object
  with `mice.mids()`: run enough iterations in each part first.
- `mbco-mi.Rmd`: one sentence, because it recommends the join without a warning.
- `troubleshooting.Rmd`: a row for the new message. Regenerate `man/`; update `.STATUS`.
- `NEWS.md`: tell users to discard curves made from joined imputations with 0.12.2 or
  earlier.

## 6. Not in this change

- **A sensitivity analysis with `X:M` and missing `M`.** Two ways exist: accept a list
  of `mids` objects, one per arm, and shift, impute and join each one per rung; or use
  products as predictors in one `mice()` call. The second recovered only 0.42 to 0.45
  of a true interaction of 0.50, so the first is the better start. Until then,
  missingmed has no valid sensitivity analysis for these models.
- **An unclear error.** `sensitivity_mnar()` stops with "'arg' should be one of
  “roman”, “arabic”..." when the imputation used `formulas` for a single variable. The
  cause appears to be that `mice()` reads a `visitSequence` of length one as a keyword.
  Giving a formula for every variable avoids it.

## 7. Done when

The tests above pass on medfit 0.19.0 and the pinned version, and `make ci` is clean. A
script runs `sensitivity_mnar()` on ordinary imputations with 0.12.2 and with the change
(glm and lavaan; `"mc"` and `"mbco"`; `delta` and `ums`; targets `M` and `Y`), and
`identical()` holds for every `tidy()` table. The PR quotes its output.

## 8. What the reviews changed

First review:

| Finding | Change |
|---|---|
| A join with a data frame is also wrong, and draft 1 allowed it | D4 reversed; tests 2 and 4 |
| `cbind()` can lose the mark; `filter()` can change results | Known gaps; help page |
| "Every rung would be wrong" was too strong, and the message sent `X:M` users to a method that does not work | New message |
| One test could pass for the wrong reason, and `rbind(a, b, c)` drops `c` | Tests match the message; nested calls |
| The table could not be reproduced | New table with its data model and 50 imputations |

Second review. It built the check in a copy of the package: test groups 1 and 2 ran without
an error before it and stopped after it, and 304 existing sensitivity expectations
still passed.

| Finding | Change |
|---|---|
| `mice.mids()` erases the mark and damages the joined object | Known gaps; a warning in the guide |
| The message named `mice.mids(newdata =)`, which usually leaves no mark | Clause removed |
| One call for all rows is wrong if the parts differ: 0.27, against 0.34 joined and 0.36 with complete data (12 data sets) | The message says that the model must allow for the difference, and that incomplete `M` with `X:M` has no valid way yet |
| Reading the step's name can crash after `do.call()` | The helper is given in full, with tests |
| "Identical to 0.12.2" had no method | Section 7 |
