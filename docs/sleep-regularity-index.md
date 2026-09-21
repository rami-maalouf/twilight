# Sleep regularity index

Twilight displays a **7-, 14-, or 28-day rolling SRI** (7 days by default), estimated from completed sleep logs.
Each point is calculated directly from the selected number of complete noon-to-noon days
ending on the displayed date. The history selector changes the visible dates,
not the calculation window.

## Definition and calculation

The published definition compares binary sleep/wake states exactly 24 hours
apart:

`SRI = 200 × P(same state at t and t + 24 hours) - 100`

For seven complete 24-hour days there are six day-to-day comparisons. Each
comparison covers a full 24 hours, including both sleep and wake. Averaging
these six equally weighted comparisons is algebraically identical to calculating
SRI across the seven-day window. This is not an additional moving average of
already overlapping weekly SRI scores.

The implementation merges overlapping sleep intervals, shifts the next day's
intervals back by exactly 24 hours, and measures their symmetric difference:

`mismatched seconds = sleep A + sleep B - 2 × overlapping sleep`

`day-to-day score = 100 - 200 × mismatched seconds / 86400`

This computes agreement continuously, without rounding boundaries into epochs.
The faint chart bars show the day-to-day scores; the line shows the weekly SRI.
A one-hour shift in both bedtime and wake time gives two hours of disagreement:
`100 - 200 × 2 / 24 = 83.3333`. Identical schedules score 100. Opposite 12-hour
sleep/wake schedules score -100. Negative values are preserved.

The window picker uses 6, 13, or 27 comparisons for 7, 14, or 28 days,
respectively. The equation and completeness policy are identical for all three.

## Coverage and limitations

- All valid completed sessions for the sleep profile are included, including naps.
- A day with any logged sleep is assumed to have complete logging; time outside
  the logs is assumed awake. This is an assumption, not measured wakefulness.
- Days with no logs are unknown, not all-awake. Twilight cannot distinguish an
  unlogged night from an actual all-nighter with its current data model.
- Imported Apple Health sessions contain sleep envelopes, not every individual
  stage or awakening. Unrecorded awakenings or naps affect the estimate.
- Duplicate and overlapping sessions are unioned, not counted twice.
- Future/in-progress sessions and sessions longer than 24 hours are excluded.
- Only complete noon-to-noon days in the current time zone are used. DST days
  lasting 23 or 25 hours are excluded, along with comparisons involving them.
  This is a conservative coverage policy; the published equation itself does
  not require discarding DST days.
- A rolling point requires all adjacent-day comparisons in that specific
  selected window. This is a display/coverage policy, not a clinical threshold.
- Missing weekly points break the line. Older scores are not carried forward.
- Chart lines use linear interpolation so the drawing cannot overshoot the
  calculated values. A line between daily points is visual interpolation only.

SRI measures regularity, not sufficient sleep or individual disease risk.

## Verification

The tests compare the interval calculation with an independent minute-by-minute
implementation of the published binary-state equation across 24 deterministic
random schedules with minute-aligned boundaries. Additional cases cover timing
shifts, naps, fragmentation, overlapping records, noon crossings, negative scores,
missing days, stale data, both DST transitions, rolling-window expiration, and
history selection preserving lookback. UI tests cover the home tab order, chart,
selection, history control, and explanation.

## References

- Phillips et al. (2017), [original SRI paper](https://doi.org/10.1038/s41598-017-03171-4).
- Fischer et al. (2021), [equation 5 and practical properties](https://pmc.ncbi.nlm.nih.gov/articles/PMC8503839/).
