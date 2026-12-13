<!-- claude-projects-attribution: {"github_login":"h3pdesign"} -->
_Requested by **h3p** · [project thread](https://claude.ai/code/project/chan_0162XwS7JitkxfykqogjHFHe?thread=cmsg_0162XwS7JitkxfykqogjHFHe5hbLsV7nb5RTuYmJifYBAC)_

## Summary
- Adds a second hero image, `neon-hero-devices-b-{960,1600,2400}.{avif,webp}`: dark appearance on Mac, iPad and iPhone, light on the iPhone Duo, plus the Apple Watch. Same size as the current hero, so the layout doesn't shift.
- A small inline script after the hero `<picture>` on all 7 locale pages picks one of the two variations at random on each page load. Without JavaScript the current hero shows.

## Notes
- All devices use Apple's bezels. Checked locally with Playwright that both variations load without page errors.
- The site deploys from `main`; run the Pages workflow with this commit (or develop) to publish it before the next release merge.
