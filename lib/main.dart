import 'package:material_ui/material_ui.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/role_dashboard.dart';
import 'services/auth_api.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ThemeMode _themeMode = ThemeMode.system;
  AuthSession? _session;

  static const _seedGreen = Color(0xFF287A52);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seedGreen,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F8F3),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF5F8F3),
          foregroundColor: Color(0xFF173B2A),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seedGreen,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: _session == null
          ? AuthScreen(onAuthenticated: (session) {
              setState(() => _session = session);
            })
          : _session!.user.role == 'customer'
              ? HomeScreen(
                  themeMode: _themeMode,
                  onThemeModeChanged: (mode) =>
                      setState(() => _themeMode = mode),
                  authToken: _session!.token,
                  onLogout: () => setState(() => _session = null),
                )
              : RoleDashboard(
                  session: _session!,
                  onLogout: () => setState(() => _session = null),
                ),
    );
  }
}
