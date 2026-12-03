
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializar Supabase
  await Supabase.initialize(
    url: 'https://gzwwnsxhsroiyuhhfigf.supabase.co',
    publishableKey: 'sb_publishable_XCprPU5Trnnm0dSoqTaXGQ_BS_B2Ycx',
  );

  // Iniciar CafeterIA ESCOM
  runApp(
    const ProviderScope(
      child: CafeteriaApp(),
    ),
  );
}
