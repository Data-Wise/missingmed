# MDMediationFit: per-imputation mediation fits (S7)

An S7 class holding the result of fitting a mediation model across all
imputations. Its defining feature is `per_imputation`: a list of
**named**
[medfit::MediationData](https://data-wise.github.io/medfit/reference/MediationData.html)
objects, one per imputation. This list is what the MBCO-MI path
consumes, because MBCO does not commute with Rubin's rules (D4-stacked
MBCO needs the per-imputation fits, not the pooled estimate).

## Usage

``` r
MDMediationFit(
  per_imputation = list(),
  m = integer(0),
  engine = "glm",
  conf_int = FALSE,
  conf_level = 0.95,
  weights = NULL,
  source = NULL,
  df_residual = NULL
)
```

## Arguments

- per_imputation:

  A list of named
  [medfit::MediationData](https://data-wise.github.io/medfit/reference/MediationData.html)
  objects (length `m`).

- m:

  Integer number of imputations.

- engine:

  medfit fitting engine used (e.g. `"glm"`).

- conf_int:

  Logical; whether output carries confidence intervals.

- conf_level:

  Numeric in (0, 1); confidence level.

- weights:

  (IPW) Full-length numeric IPW weight vector (`NA` for dropped rows);
  `NULL` for MI fits.

- source:

  The originating
  [MDMediationData](https://data-wise.github.io/missingmed/reference/MDMediationData.md)
  (retained so MBCO can refit constrained/unconstrained models against
  the imputed data).

- df_residual:

  Residual degrees of freedom of the mediator and the outcome model
  (`m`, `y`) in the first dataset.
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  records them with `engine = "glm"` if the number of rows of the fit
  may not give them, such as with prior weights of zero; else `NULL`.

## Value

An `MDMediationFit` S7 object.

## Details

It is the S7 successor of the removed S4 `SemResults` class.

## See also

[`run()`](https://data-wise.github.io/missingmed/reference/run.md),
[`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md)
