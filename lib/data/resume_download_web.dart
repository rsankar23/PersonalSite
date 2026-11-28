import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const String kResumeFileName = 'RevathSankar-Resume.pdf';

/// Resolved against the page URL, so it respects the base href (e.g. /PersonalSite/ on GitHub Pages).
Future<void> downloadResume(BuildContext context) async {
  final url = Uri.base.resolve(kResumeFileName).toString();
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = kResumeFileName;
  web.document.body!.append(link);
  link.click();
  link.remove();
}
