import 'dart:io';

import 'package:parkkeys_server/app.dart';
import 'package:parkkeys_server/db.dart';
import 'package:parkkeys_server/ml.dart';
import 'package:parkkeys_server/util.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  Config.load();
  final db = Db(Config.s('DB_FILE', 'data/parkkeys.json'));
  await db.load();
  if (Config.b('SEED_ROUTES', true)) seedRoutes(db);
  openAllRoutes(db);
  await seedAdmin(db);
  Ml.train(db);
  await burnTime('warm-up'); // prepares the bcrypt isolate so the first login is not slower

  final port = Config.i('PORT', 8000);
  final server = await io.serve(buildApp(db), InternetAddress.anyIPv4, port);
  stdout.writeln('Park Keys API running on http://127.0.0.1:${server.port}  (model: ${Ml.info()})');
  if (Config.smtpUser.isEmpty) {
    stdout.writeln('SMTP_USER is empty -> email codes will be printed here instead of sent.');
  }

  Future<void> stop(ProcessSignal _) async {
    await db.flush();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(stop);
  if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(stop);
}
