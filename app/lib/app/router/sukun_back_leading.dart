import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/app/router/role_navigation_shell.dart';
import 'package:sukun_life/core/auth/app_session.dart';
import 'package:sukun_life/core/auth/auth_providers.dart';

/// The one Back button of a page, for `AppBar(leading: ...)`.
///
/// Returns null when the app bar already shows its own Back arrow, and on
/// bottom-bar destinations. On a page opened directly (a link, a notification
/// or `context.go`) it leads to that page's parent.
Widget? sukunBackLeading(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || route.impliesAppBarDismissal) return null;
  // Outside the router there is nowhere to go back to.
  final path = _routePath(route.settings);
  if (path == null || GoRouter.maybeOf(context) == null) return null;
  final session = _session(context);
  if (isNavigationRoot(path, session)) return null;
  return BackButton(
    key: const Key('navigation-back'),
    onPressed: () => context.go(navigationParent(path, session)),
  );
}

/// The address of this very page. go_router keys a page by its full pattern
/// and passes the parameters as arguments.
///
/// Not `GoRouterState.of`: it can loop forever while the shell around a page
/// is rebuilt and that page is being replaced, which freezes the app.
String? _routePath(RouteSettings settings) {
  if (settings is! Page) return null;
  final key = settings.key;
  if (key is! ValueKey<String> || !key.value.startsWith('/')) return null;
  final arguments = settings.arguments;
  final parameters = arguments is Map ? arguments : const <Object?, Object?>{};
  return key.value.replaceAllMapped(
    RegExp(r':(\w+)'),
    (match) => '${parameters[match[1]] ?? match[0]}',
  );
}

AppSession? _session(BuildContext context) {
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(appSessionProvider).value;
  } catch (_) {
    return null;
  }
}
