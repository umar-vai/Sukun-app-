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
  if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) return null;
  final String path;
  try {
    path = GoRouterState.of(context).uri.path;
  } catch (_) {
    // Outside the router there is nowhere to go back to.
    return null;
  }
  final session = _session(context);
  if (isNavigationRoot(path, session)) return null;
  return BackButton(
    key: const Key('navigation-back'),
    onPressed: () => context.go(navigationParent(path, session)),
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
