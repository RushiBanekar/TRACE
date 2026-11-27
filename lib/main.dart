import 'package:flutter/material.dart';

import 'ui/dashboard_screen.dart';
import 'ui/theme.dart';

void main() {
  runApp(const WorkbenchApp());
}

class WorkbenchApp extends StatelessWidget {
  const WorkbenchApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Workbench',
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: const DashboardScreen(),
    );
  }
}
