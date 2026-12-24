# Motion guidelines

Based on Emil Kowalski's design engineering rules (`emil-design-eng`), adapted
to Flutter. They extend section 15 of `docs/FINAL_UI_REFERENCE.md`. All values
live in `app/lib/app/theme/sukun_motion.dart`; do not write new durations or
curves inside a screen.

| Situation | Use |
|---|---|
| Tap on a card, tile, pill or tab | `SukunPressable` around the surface, with its callback passed to `InkWell.onHighlightChanged` |
| Tap on a Material button | Nothing to do, the theme handles it |
| Colour or selection change | `SukunMotion.fast` with `Curves.ease` |
| Enter or leave | `SukunMotion.easeOut`, leaving faster than entering |
| Movement across the screen (scroll to) | `SukunMotion.easeInOut`, wrapped in `SukunMotion.movement` |
| Dialog | `showSukunDialog` instead of `showDialog` |
| Bottom sheet | `sheetAnimationStyle: SukunMotion.sheet` |
| Popup menu | `popUpAnimationStyle: SukunMotion.menu` |
| One task finished | `showSukunDoneMessage` |
| The whole day finished | `SukunCelebration` with `SukunCompletionMark` |
| Progress bar | `SukunProgressBar` |

Rules:

1. Bottom-bar destinations switch at once. New ones must be added to
   `SukunPageTransitionsBuilder.instantRoutes`.
2. Stay under 300 ms. Only sheets may take longer.
3. Never use a bare `AnimatedContainer`; its default curve is linear.
4. Progress moves only when progress changes, not each time a page opens.
5. With reduced motion, keep fades and colour, drop movement.
6. The website uses `SukunPageTransitionsBuilder`. Installed apps keep the
   platform transition and its back gesture.
