## Branch protection and signed commits

- `main` is protected by a GitHub ruleset: it can't be deleted or force-pushed.
- Every commit that reaches `main` must be signed (shown as Verified on GitHub).
- Changes go through a pull request, and only merge commits are allowed. The commits on your branch land on `main` as they are, so sign them too.

## App Store submissions

- Submit builds to the App Store only through the App Store Connect API, authenticated with an App Store Connect API key.
- Never upload or submit manually through Xcode (Organizer) or Transporter.
