import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_info.dart';
import '../services/pro.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _open(BuildContext c, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && c.mounted) {
      ScaffoldMessenger.of(c)
          .showSnackBar(SnackBar(content: Text('Could not open $uri')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final legalese = '\u00a9 ${DateTime.now().year} $kDeveloperName';
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        children: [
          ListTile(
            title: const Text(kAppName),
            subtitle: Text('Version $kAppVersion\n$legalese'),
          ),
          if (kUnlockAllForTesting)
            const ListTile(
              leading: Icon(Icons.warning_amber, color: Colors.redAccent),
              title: Text('TEST BUILD: all Pro features unlocked'),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            onTap: () => _open(context, Uri.parse(kPrivacyUrl)),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of use'),
            onTap: () => _open(context, Uri.parse(kTermsUrl)),
          ),
          ListTile(
            leading: const Icon(Icons.mail_outline),
            title: const Text('Contact support'),
            subtitle: const Text(kSupportEmail),
            onTap: () => _open(
                context,
                Uri(
                    scheme: 'mailto',
                    path: kSupportEmail,
                    query: 'subject=$kAppName%20support')),
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('Open-source licenses'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: kAppName,
              applicationVersion: kAppVersion,
              applicationLegalese: legalese,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(kRefundNotice, style: TextStyle(color: Colors.grey)),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(kVoiceNotice, style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }
}
