## Branch protection and signed commits

- `main` is protected by a GitHub ruleset: it can't be deleted or force-pushed.
- Every commit that reaches `main` must be signed (shown as Verified on GitHub).
- Changes go through a pull request, and only merge commits are allowed. The commits on your branch land on `main` as they are, so sign them too.
