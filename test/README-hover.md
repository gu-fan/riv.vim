# Hover benchmark

Run from the repository root:

```sh
vim -Nu NONE -i NONE -n -es -S test/bench_hover.vim
RIV_BENCH_MODE=compare vim -Nu NONE -i NONE -n -es -S test/bench_hover.vim
```

Capture the baseline before changing production code. The default output is
`/tmp/riv_bench_hover_baseline`; `RIV_BENCH_DIR` selects another directory.
Existing baseline snapshots are never overwritten. `RIV_BENCH_RUNTIME` can
prepend an archived baseline runtime without replacing the working tree.
Each timing is three samples and their median. Compare mode checks the full
330-entry match snapshot and cache/TTL regressions. Temporary fixtures are
retained in the output directory; no project files are saved.

Hover lines exceeding `min(g:riv_link_hover_maxcol, &l:synmaxcol)` are skipped
and the window's 2match is cleared. The new option defaults to 5000 bytes;
`synmaxcol=0` means only the configured limit applies. Columns and length use
Vim's byte units, conservatively bounding multibyte lines too.

File and directory probes expire after 0.5 seconds, configurable through
`s:hover_probe_ttl` at the top of `autoload/riv/link.vim`. At most 128 paths
are retained; the probe cache is cleared at capacity. Expiry is checked on
the next hover invocation, not by a timer.

Complex phrase/role matches in modified buffers use exact-column caching:
legacy column-dependent regexes disagree with unmodified range caching at
some delimiters. Plain WORD links reuse their range in either state.
The modified bit is an additional cache discriminator, not a cache gate.
No target patterns or `match_object()` semantics are changed.
