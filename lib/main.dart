import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'core/config.dart';
import 'core/demo/demo_repositories.dart';
import 'core/theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/logic/auth_cubit.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/home/home_shell.dart';
import 'features/projects/data/projects_repository.dart';
import 'features/parties/data/parties_repository.dart';
import 'features/reports/data/reports_repository.dart';
import 'features/sales/data/sales_repository.dart';
import 'features/treasury/data/treasury_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppConfig.demo) {
    final session = DemoSession();
    final projects = DemoProjectsRepository(session);
    final sales = DemoSalesRepository(session, projects);
    final treasury = DemoTreasuryRepository(session, sales);
    final parties = DemoPartiesRepository(session, treasury);
    runApp(App(
      auth: DemoAuthRepository(session),
      projects: projects,
      sales: sales,
      treasury: treasury,
      parties: parties,
      reports: DemoReportsRepository(session, treasury, parties),
    ));
    return;
  }

  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );

  final client = Supabase.instance.client;
  runApp(App(
    auth: AuthRepository(client),
    projects: ProjectsRepository(client),
    sales: SalesRepository(client),
    treasury: TreasuryRepository(client),
    parties: PartiesRepository(client),
    reports: ReportsRepository(client),
  ));
}

class App extends StatelessWidget {
  final AuthRepository auth;
  final ProjectsRepository projects;
  final SalesRepository sales;
  final TreasuryRepository treasury;
  final PartiesRepository parties;
  final ReportsRepository reports;
  const App({
    super.key,
    required this.auth,
    required this.projects,
    required this.sales,
    required this.treasury,
    required this.parties,
    required this.reports,
  });

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<ProjectsRepository>.value(value: projects),
        RepositoryProvider<SalesRepository>.value(value: sales),
        RepositoryProvider<TreasuryRepository>.value(value: treasury),
        RepositoryProvider<PartiesRepository>.value(value: parties),
        RepositoryProvider<ReportsRepository>.value(value: reports),
      ],
      child: BlocProvider(
        create: (context) => AuthCubit(context.read<AuthRepository>())..start(),
        child: MaterialApp(
          title: 'حسابات العقارات',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          // شريط "تجريبي" في الركن علشان محدش يفتكر إن البيانات بتتحفظ
          builder: (context, child) => AppConfig.demo
              ? Banner(
                  message: 'DEMO',
                  location: BannerLocation.topEnd,
                  child: child!,
                )
              : child!,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const [Locale('ar', 'EG')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: BlocBuilder<AuthCubit, AuthState>(
            builder: (context, state) => switch (state) {
              AuthStarting() => const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                ),
              AuthSignedOut() => const LoginScreen(),
              // key بالـ id علشان لو حد تاني دخل، كل البيانات تتحمّل من الأول
              AuthSignedIn(:final user) =>
                HomeShell(key: ValueKey(user.id), user: user),
            },
          ),
        ),
      ),
    );
  }
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'بيانات Supabase مش موجودة.\n'
              'شغّل التطبيق بالأمر:\n'
              'flutter run --dart-define-from-file=env.json',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      ),
    );
  }
}
