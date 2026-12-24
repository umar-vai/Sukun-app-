import 'package:flutter/material.dart';

/// One motion language for the whole app: short, ease-out, and quiet.
///
/// Rules (docs/ui/MOTION_GUIDELINES.md):
/// - things the user does all day (tabs, navigation) barely move;
/// - entering and leaving use [easeOut], never ease-in;
/// - interface motion stays under 300 ms, only sheets may take longer;
/// - leaving is faster than entering;
/// - reduced motion keeps fades and drops movement.
abstract final class SukunMotion {
  static const Duration press = Duration(milliseconds: 140);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 200);
  static const Duration page = Duration(milliseconds: 220);
  static const Duration pageExit = Duration(milliseconds: 160);

  /// Finishing an amal: a tick drawing itself, a progress bar filling up.
  static const Duration celebrate = Duration(milliseconds: 280);

  /// Strong ease-out for anything entering, leaving or answering a tap.
  static const Curve easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Strong ease-in-out for things that travel while staying on screen.
  static const Curve easeInOut = Cubic(0.77, 0, 0.175, 1);

  /// iOS-like curve for sheets and side panels.
  static const Curve drawer = Cubic(0.32, 0.72, 0, 1);

  /// Bottom sheets: `showModalBottomSheet(sheetAnimationStyle: ...)`.
  static const AnimationStyle sheet = AnimationStyle(
    curve: drawer,
    duration: Duration(milliseconds: 320),
    reverseCurve: FlippedCurve(drawer),
    reverseDuration: Duration(milliseconds: 220),
  );

  /// Popup menus: `PopupMenuButton(popUpAnimationStyle: ...)`.
  static const AnimationStyle menu = AnimationStyle(
    curve: easeOut,
    duration: Duration(milliseconds: 180),
    reverseDuration: Duration(milliseconds: 120),
  );

  /// True when the device or browser asks for less motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or no time at all when the user asked for less motion.
  /// For movement (scrolling, scaling) only; keep colour and fade as is.
  static Duration movement(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Page change: the new page fades in and settles up a few pixels.
///
/// The [instantRoutes] are the bottom-bar destinations. They are opened tens
/// of times a day, so they switch at once instead of replaying a transition.
class SukunPageTransitionsBuilder extends PageTransitionsBuilder {
  const SukunPageTransitionsBuilder();

  static const Set<String> instantRoutes = {
    '/',
    '/my-routines',
    '/resources',
    '/account',
    '/announcements',
    '/patient/home',
    '/admin/dashboard',
    '/admin/users',
    '/admin/library',
    '/admin/announcements',
  };

  static const double _rise = 10;

  @override
  Duration get transitionDuration => SukunMotion.page;

  @override
  Duration get reverseTransitionDuration => SukunMotion.pageExit;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (instantRoutes.contains(route.settings.name)) return child;
    final reduced = SukunMotion.reduced(context);
    return _EaseOutBothWays(
      parent: animation,
      builder: (context, eased) => FadeTransition(
        opacity: eased,
        child: AnimatedBuilder(
          animation: eased,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, reduced ? 0 : (1 - eased.value) * _rise),
            child: child,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Gives [builder] an eased animation that starts fast in both directions.
/// Playing one ease-out curve backwards would turn the exit into an ease-in.
class _EaseOutBothWays extends StatefulWidget {
  const _EaseOutBothWays({required this.parent, required this.builder});

  final Animation<double> parent;
  final Widget Function(BuildContext context, Animation<double> eased) builder;

  @override
  State<_EaseOutBothWays> createState() => _EaseOutBothWaysState();
}

class _EaseOutBothWaysState extends State<_EaseOutBothWays> {
  late CurvedAnimation _eased = _curve();

  CurvedAnimation _curve() => CurvedAnimation(
    parent: widget.parent,
    curve: SukunMotion.easeOut,
    reverseCurve: const FlippedCurve(SukunMotion.easeOut),
  );

  @override
  void didUpdateWidget(_EaseOutBothWays oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parent == widget.parent) return;
    _eased.dispose();
    _eased = _curve();
  }

  @override
  void dispose() {
    _eased.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _eased);
}

/// Opens a centred dialog that fades in from 96% size instead of popping in.
/// Same contract as [showDialog].
Future<T?> showSukunDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    _SukunDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierColor: Theme.of(context).dialogTheme.barrierColor,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    ),
  );
}

class _SukunDialogRoute<T> extends DialogRoute<T> {
  _SukunDialogRoute({
    required super.context,
    required super.builder,
    required super.themes,
    super.barrierDismissible,
    Color? barrierColor,
  }) : super(
         barrierColor: barrierColor ?? Colors.black54,
         traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
         animationStyle: const AnimationStyle(
           curve: SukunMotion.easeOut,
           duration: SukunMotion.standard,
           reverseCurve: FlippedCurve(SukunMotion.easeOut),
         ),
       );

  static final Animatable<double> _scale = Tween<double>(begin: 0.96, end: 1);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    context,
    animation,
    secondaryAnimation,
    SukunMotion.reduced(context)
        ? child
        : _EaseOutBothWays(
            parent: animation,
            builder: (context, eased) =>
                ScaleTransition(scale: eased.drive(_scale), child: child),
          ),
  );
}

/// Plays one short entrance when [child] first appears. For surfaces that are
/// not routes (the audio player, the notice popup) and would otherwise pop in.
class SukunEntrance extends StatelessWidget {
  const SukunEntrance({
    super.key,
    required this.child,
    this.rise = 0,
    this.scaleFrom = 1,
  });

  final Widget child;

  /// Pixels travelled upwards.
  final double rise;
  final double scaleFrom;

  @override
  Widget build(BuildContext context) {
    final reduced = SukunMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: SukunMotion.page,
      curve: SukunMotion.easeOut,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, reduced ? 0 : (1 - value) * rise),
          child: Transform.scale(
            scale: reduced ? 1 : scaleFrom + (1 - scaleFrom) * value,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Button outline that pulls in slightly while pressed, so the whole button
/// answers the finger. Material animates between the two shapes itself.
@immutable
class SukunButtonBorder extends OutlinedBorder {
  const SukunButtonBorder({super.side, required this.radius, this.press = 0});

  final double radius;

  /// 0 at rest, 1 while pressed.
  final double press;

  /// Scale of a pressed button, shared with its label.
  static const double pressedScale = 0.97;

  RRect _outline(Rect rect) {
    final amount = (1 - pressedScale) / 2 * press;
    return RRect.fromRectAndRadius(
      Rect.fromLTRB(
        rect.left + rect.width * amount,
        rect.top + rect.height * amount,
        rect.right - rect.width * amount,
        rect.bottom - rect.height * amount,
      ),
      Radius.circular(radius),
    );
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_outline(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_outline(rect).deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawRRect(
      _outline(rect).inflate(side.strokeOffset / 2),
      side.toPaint(),
    );
  }

  @override
  SukunButtonBorder copyWith({BorderSide? side}) =>
      SukunButtonBorder(side: side ?? this.side, radius: radius, press: press);

  @override
  ShapeBorder scale(double t) =>
      SukunButtonBorder(side: side.scale(t), radius: radius * t, press: press);

  static SukunButtonBorder _lerp(
    SukunButtonBorder a,
    SukunButtonBorder b,
    double t,
  ) => SukunButtonBorder(
    side: BorderSide.lerp(a.side, b.side, t),
    radius: a.radius + (b.radius - a.radius) * t,
    press: a.press + (b.press - a.press) * t,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is SukunButtonBorder ? _lerp(a, this, t) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is SukunButtonBorder ? _lerp(this, b, t) : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) =>
      other is SukunButtonBorder &&
      other.side == side &&
      other.radius == radius &&
      other.press == press;

  @override
  int get hashCode => Object.hash(side, radius, press);
}

/// Adds the shared press response to a themed button style.
ButtonStyle sukunPressableButton(
  ButtonStyle style, {
  required double radius,
}) => style.copyWith(
  animationDuration: SukunMotion.press,
  shape: WidgetStateProperty.resolveWith(
    (states) => SukunButtonBorder(
      radius: radius,
      press: states.contains(WidgetState.pressed) ? 1 : 0,
    ),
  ),
  foregroundBuilder: (context, states, child) => AnimatedScale(
    scale: states.contains(WidgetState.pressed) && !SukunMotion.reduced(context)
        ? SukunButtonBorder.pressedScale
        : 1,
    duration: SukunMotion.press,
    curve: SukunMotion.easeOut,
    child: child,
  ),
);
