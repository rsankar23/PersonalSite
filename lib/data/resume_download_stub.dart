import 'package:flutter/widgets.dart';

import '../widgets/common.dart';

const String kResumeUrl =
    'https://rsankar23.github.io/PersonalSite/RevathSankar-Resume.pdf';

Future<void> downloadResume(BuildContext context) => openLink(context, kResumeUrl);
