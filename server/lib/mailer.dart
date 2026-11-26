import 'dart:io';

import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import 'util.dart';

/// Same look as the app: mint page, white card with a bold navy outline and hard shadow,
/// deep green header and a solid green code box.
String _html(String code, String title, String line) => '''<!doctype html><html><body style="margin:0;background:#eef6ef;padding:28px 14px;font-family:Segoe UI,Arial,sans-serif">
<table role="presentation" width="100%" cellspacing="0" cellpadding="0"><tr><td align="center">
<table role="presentation" width="460" cellspacing="0" cellpadding="0" style="max-width:460px;width:100%;background:#ffffff;border:2px solid #1b1b3a;border-radius:22px;border-bottom:6px solid #1b1b3a;border-right:6px solid #1b1b3a;overflow:hidden">
<tr><td style="background:#004d1a;padding:18px 28px;border-bottom:2px solid #1b1b3a;color:#ffffff;font-weight:900;font-size:16px;letter-spacing:2px">PARK KEYS</td></tr>
<tr><td style="padding:26px 28px 0;color:#1b1b3a;font-size:24px;font-weight:900;letter-spacing:-0.5px">$title</td></tr>
<tr><td style="padding:8px 28px 0;color:#6a6985;font-size:14px;line-height:1.55">$line</td></tr>
<tr><td align="center" style="padding:24px 28px">
<div style="display:inline-block;background:#004d1a;border:2px solid #1b1b3a;border-bottom:5px solid #1b1b3a;border-right:5px solid #1b1b3a;border-radius:16px;padding:14px 26px;color:#ffffff;font-size:34px;font-weight:900;letter-spacing:10px">$code</div></td></tr>
<tr><td style="padding:0 28px 26px;color:#6a6985;font-size:12px;line-height:1.55">This code expires in 10 minutes. If you did not ask for it, you can safely ignore this email.</td></tr>
</table>
<div style="padding-top:14px;color:#6a6985;font-size:12px">Park Keys · Fair. Simple. Organized.</div>
</td></tr></table></body></html>''';

/// Sends the code through Gmail (App Password). Never throws: a mail problem must not crash a request.
/// Call it WITHOUT await so the API answers instantly while Gmail does its work.
Future<void> sendCodeEmail(String to, String code, String purpose) async {
  final login = purpose == 'login';
  final subject = login ? 'Your Park Keys login code' : 'Your Park Keys verification code';
  final title = login ? 'Log in to Park Keys' : 'Verify your email';
  final line = login ? 'Enter this code to finish logging in.' : 'Enter this code to finish creating your account.';

  if (Config.smtpUser.isEmpty || Config.smtpPass.isEmpty) {
    stdout.writeln('[Park Keys] SMTP not set. Code for $to ($purpose): $code');
    return;
  }
  try {
    final server = gmail(Config.smtpUser, Config.smtpPass);
    final message = Message()
      ..from = Address(Config.smtpUser, Config.mailName)
      ..recipients.add(to)
      ..subject = subject
      ..text = '$title\n\nYour code: $code\n\n$line\nIt expires in 10 minutes.'
      ..html = _html(code, title, line);
    await send(message, server);
    stdout.writeln('[Park Keys] Code email sent to $to');
  } catch (e) {
    stderr.writeln('[Park Keys] EMAIL FAILED to $to: $e');
  }
}
