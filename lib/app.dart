import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/routes/app_router.dart';
import 'core/theme/app_theme.dart';
import 'shared/widgets/offline_gate.dart';
import 'shared/widgets/session_timeout.dart';

class MhuApp extends ConsumerWidget {
  const MhuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'MHU',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: appRouter,
      builder: (context, child) => OfflineGate(
        child: SessionTimeout(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}