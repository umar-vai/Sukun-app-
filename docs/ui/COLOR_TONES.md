# Day and night colours

`app/lib/app/theme/sukun_tones.dart` holds the text, icon and surface colours
that work in both modes. Day values are the brand tokens, unchanged.

| Need | Use |
|---|---|
| Title, secondary text, accent text or icon | `context.tones.ink`, `.muted`, `.strong` |
| Primary-coloured icon or text | `context.accentText` |
| Card, light tint, border | `context.tones.card`, `.tint`, `.hairline` |
| Status | `context.tones.success` on `.successSoft`, and the same for warning and error |
| Hero header, brand button, badge | `SukunColors`, the same in both modes |

Do not put `Colors.white`, `SukunColors.muted`, `.nightNavy` or `.deepTide`
directly on a card or as text: they do not adapt at night.
`test/app/theme/sukun_tones_test.dart` keeps every pair at 4.5:1 or better for
all three palettes.
