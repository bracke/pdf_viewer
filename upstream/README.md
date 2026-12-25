# M1 sister-library changes

These incremental bundles carry one commit each from isolated integration copies.
The matching format-patches are for review or use with git am. Use one format per
library. Neither the original sibling checkouts nor GitHub received these commits.

| Library | Required base | Bundled main |
|---|---|---|
| pdflib | 952425ddae17e22c42118127a515262bdfcb615b | 0f4e17457bdcb396aa08bba1f7164b766067bd69 |
| guikit | 775fd03abb3e00e0cad71a1e4d6a1ca4b4da38c1 | d644c800e1545897e260d84608b50b3b84ec80c9 |

From the viewer root, with clean writable sibling checkouts on main at the named
bases, the following commands reproduce the local integration. Each merge allows
only a fast-forward. They do not push changes.

```
git -C ../pdflib bundle verify "$PWD/upstream/pdflib.bundle"
git -C ../pdflib fetch "$PWD/upstream/pdflib.bundle" refs/heads/main
git -C ../pdflib merge --ff-only FETCH_HEAD
git -C ../guikit bundle verify "$PWD/upstream/guikit.bundle"
git -C ../guikit fetch "$PWD/upstream/guikit.bundle" refs/heads/main
git -C ../guikit merge --ff-only FETCH_HEAD
```

I verified each bundle and fetched and merged it in a fresh clone of the base.
Applying the corresponding patch to the base index produced the same Git tree.

| Library | Integrated tree |
|---|---|
| pdflib | c3c411721a8385322b6c25f6a668bb3f1c29e375 |
| guikit | 421eefeaadf60cb68a820d358e1bec725cc7bf6a |

See [acceptance evidence](../docs/TASK_STATUS.md) for the open M1 checks.

On 25 December, pdflib main had advanced to
`1fe5994cdd68b848448fd5811e43b2128184763e` and its worktree had an unrelated
merge in progress. The fast-forward instructions above apply only to the
listed bases. The pdflib patch passed `git apply --cached --check` against
the newer commit in an isolated index. Guikit passed the same check at
its listed base. Neither check changes a branch or resolves a pending merge.
The viewer integration tests use the bundled revisions.

The unrelated merge subsequently completed. The patch also passed
`git apply --check` at clean pdflib main
`b3a2dc26e273786b826b69d57405ace291fe2cee`. That revision includes
changes beyond the original integration base. It cannot fast-forward
to the original bundle.

On 25 December both original local main branches were fast-forwarded. Pdflib
moved from a142763 to ec6a792 from obj/evidence/pdflib-d37-candidate.bundle. Guikit
moved from 775fd03 to d644c80. Neither was pushed. The concurrent uncommitted pdflib
work touched no merged path and its status was unchanged. The viewer then built and
passed its 13 tests against the original checkouts.
