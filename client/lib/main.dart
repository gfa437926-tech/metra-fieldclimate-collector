import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/dashboard_screen.dart';

const _defaultApiBase = String.fromEnvironment(
  'FIELDCLIMATE_API_BASE',
  defaultValue: 'http://127.0.0.1:5187',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final savedUrl = preferences.getString('apiBaseUrl');
  runApp(FieldClimateApp(initialApiUrl: savedUrl ?? _defaultApiBase));
}

class FieldClimateApp extends StatelessWidget {
  const FieldClimateApp({super.key, required this.initialApiUrl});

  final String initialApiUrl;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'محطات FieldClimate',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff087f70),
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xfff3f7f6),
          cardTheme: const CardThemeData(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
              side: BorderSide(color: Color(0xffdce8e5)),
            ),
          ),
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DashboardScreen(initialApiUrl: initialApiUrl),
        ),
      );
}
