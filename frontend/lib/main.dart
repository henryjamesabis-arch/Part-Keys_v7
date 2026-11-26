import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/admin_home.dart';
import 'screens/auth_screen.dart';
import 'screens/driver_home.dart';
import 'screens/landing_screen.dart';
import 'screens/passenger_home.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const ParkKeysApp(),
    ),
  );
}

class ParkKeysApp extends StatelessWidget {
  const ParkKeysApp({super.key});

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppState, ThemeMode>((s) => s.themeMode);
    return MaterialApp(
      title: 'Park Keys — Community Queue System',
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // the static Neon Grid sits behind every screen
      builder: (context, child) => NeonBackground(child: child ?? const SizedBox.shrink()),
      home: const Root(),
    );
  }
}

/// No blocking splash any more: the app opens straight into the Gate (instant).
class Root extends StatelessWidget {
  const Root({super.key});
  @override
  Widget build(BuildContext context) => const Gate();
}

/// Decides which screen to show: landing, auth, or the home for the user's role.
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    Widget child;
    String key;
    if (!app.ready) {
      key = 'loading';
      child = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (app.user == null) {
      key = app.view == 'auth' ? 'auth' : 'landing';
      child = app.view == 'auth' ? const AuthScreen() : const LandingScreen();
    } else if (app.user!.role == 'admin') {
      key = 'admin';
      child = const AdminHome();
    } else if (app.user!.role == 'driver') {
      key = 'driver';
      child = const DriverHome();
    } else {
      key = 'user';
      child = const PassengerHome();
    }
    // Short fade only (no slide). Old + new screens are both forced to full size, which also
    // removes the "Cannot hit test a render box with no size" errors.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 140),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
      child: KeyedSubtree(key: ValueKey(key), child: child),
    );
  }
}
