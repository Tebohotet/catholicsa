# Colors & type

The app's full design-token set, from `lib/theme/app_theme.dart` (`AppColors`) - matching the original St Jude prototype, reused across every screen so the app has one consistent visual language instead of generic Material defaults. These two docs sites use the exact same tokens (see `docs-shared/theme/custom.css`) rather than a separate palette.

| Token | Hex | Used for |
|---|---|---|
| `ink` | `#26241F` | Primary text |
| `paper` | `#E9E2D0` | Background (light) |
| `paperDark` | `#DDD3BA` | Secondary background, sidebars |
| `stone` | `#324054` | Headers, nav bars |
| `stoneDark` | `#232C3A` | Darker header/nav variant, dark-mode surfaces |
| `brass` | `#A9822F` | Brand accent - links, icons, primary buttons |
| `sage` | `#4C7A5E` | Secondary accent (e.g. the "sage" `Pill` tone) |

## Typography

Headings use `Times New Roman` (the `appSerif` constant) - a deliberate serif choice, not a default. Body text uses the platform's normal sans-serif.

## The "roman-numeral section" pattern

Section headers throughout the app follow one look: a small italic roman numeral in brass, the section title in serif, then a thin rule filling the remaining width (`SectionLabel` in `lib/theme/app_theme.dart`) - e.g. "I. Section Title ─────". Reuse `SectionLabel` rather than hand-rolling a new header style.

## Small reusable pieces

- `CenteredContent` - the standard max-width (960px by default) centered content wrapper used on most detail pages.
- `Pill` - small uppercase tag, three tones (`brass`, `sage`, `outline`) - e.g. "Mass", "Live", "Communion Service".
- `BannerPlaceholder` - the stone-to-dark gradient placeholder banner shown when a church/parish has no uploaded photo yet.
