import 'package:flutter/material.dart';

import 'ui/dashboard_screen.dart';
import 'ui/theme.dart';

void main() {
  runApp(const TraceApp());
}

class TraceApp extends StatelessWidget {
  const TraceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TRACE',
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: const DashboardScreen(),
    );
  }
}
