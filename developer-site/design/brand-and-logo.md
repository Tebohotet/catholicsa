# Brand & logo

## The logo

There's no designed logo artwork yet. The current logo is a text wordmark - a church glyph beside "CatholicSA" set in the app's serif typeface - defined in one place, `lib/widgets/app_logo.dart` (`AppLogo`), and used everywhere a logo appears (the page header, the landing screen). Swapping in real artwork later is meant to be a one-file change: replace the icon in that one widget with `Image.asset(...)`, and every place it's used picks up the change automatically.

This docs site and the developer site reuse the same church-glyph-plus-wordmark idea as an SVG (`docs-shared/theme/logo.svg`), so all three - the app, these docs, this developer reference - look like the same product.

## Governance

Major visual changes (the logo, the overall look and feel) need the project owner's approval before shipping - this isn't something any contributor, human or automated, should change unilaterally. Day-to-day content (a parish's own photos, their church descriptions, their Mass times) is self-serve for parish/church admins - that's a completely different, lower-stakes kind of change and doesn't need this approval.

See [Colors & type](/design/colors-and-type) for the actual palette and typography.
