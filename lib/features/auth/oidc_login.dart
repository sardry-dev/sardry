// ブラウザを使うログイン（OAuth 2.0 / SSO）。
//
// リダイレクトは RFC 8252 のループバック方式で受け取る。127.0.0.1 の空いている
// ポートで一時的に HTTP サーバーを立て、ブラウザからのリダイレクトを待つ。
// デスクトップでも Android でも同じ方法で動く（WebView やカスタムスキームが不要）。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_config.dart';
import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';

/// ブラウザ側に表示するページ。
String _resultPage(String title, String body, {required String languageCode}) {
  const esc = HtmlEscape();
  final safeLang = esc.convert(languageCode.replaceAll('_', '-'));
  final safeTitle = esc.convert(title);
  final safeBody = esc.convert(body);
  return '''
<!DOCTYPE html><html lang="$safeLang"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$safeTitle</title>
<style>
body{background:#15161A;color:#E5E7EB;font-family:system-ui,sans-serif;
display:flex;align-items:center;justify-content:center;height:100vh;margin:0}
.card{background:#1D1F24;border:1px solid #2A2D35;border-radius:16px;padding:32px 40px;text-align:center}
h1{color:#A3D900;font-size:20px;margin:0 0 8px}
</style></head><body><div class="card"><h1>$safeTitle</h1><p>$safeBody</p></div></body></html>
''';
}

/// ループバックでリダイレクトを 1 回だけ受け取るサーバー。
class LoopbackReceiver {
  LoopbackReceiver._(this._server, this.path);

  final HttpServer _server;
  final String path;

  static Future<LoopbackReceiver> start({String path = '/callback'}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return LoopbackReceiver._(server, path);
  }

  Uri get redirectUri =>
      Uri(scheme: 'http', host: '127.0.0.1', port: _server.port, path: path);

  /// リダイレクトのクエリパラメータを待つ。
  Future<Map<String, String>> waitForRedirect(
    AppLocalizations l10n, {
    Duration timeout = const Duration(minutes: 10),
  }) async {
    try {
      await for (final req in _server.timeout(timeout)) {
        if (req.uri.path != path) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          continue;
        }
        final params = req.uri.queryParameters;
        final ok = !params.containsKey('error');
        req.response.headers.contentType = ContentType.html;
        req.response.write(
          ok
              ? _resultPage(
                  l10n.authPageSuccessTitle,
                  l10n.authPageSuccessBody(AppConfig.appName),
                  languageCode: l10n.localeName,
                )
              : _resultPage(
                  l10n.authPageFailureTitle,
                  params['error_description'] ?? params['error']!,
                  languageCode: l10n.localeName,
                ),
        );
        await req.response.close();
        return params;
      }
      throw TimeoutException(l10n.authBrowserNoResponse);
    } finally {
      await close();
    }
  }

  Future<void> close() => _server.close(force: true);
}

class LoginCancelled implements Exception {
  const LoginCancelled(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<void> _openBrowser(Uri uri, AppLocalizations l10n) async {
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) throw Exception(l10n.authBrowserOpenFailed('$uri'));
}

/// OAuth 2.0（MSC2964 + MSC2966）でログインする。
/// 事前に discoverHomeserver() で client.homeserver が設定されていること。
Future<void> loginWithOAuth(Client client, AppLocalizations l10n) async {
  final receiver = await LoopbackReceiver.start();
  try {
    final redirect = receiver.redirectUri;
    final clientData = await client.registerOidcClient(
      redirectUris: [redirect],
      applicationType: OidcApplicationType.native,
      clientInformation: OidcClientInformation(
        clientName: AppConfig.clientName,
        clientUri: AppConfig.oidcClientUri,
        logoUri: null,
        tosUri: null,
        policyUri: null,
      ),
    );
    final session = await client.initOidcLoginSession(
      oidcClientData: clientData,
      redirectUri: redirect,
      prompt: 'consent',
    );
    log('auth').info('OAuth: ブラウザで認可画面を開きます');
    await _openBrowser(session.authenticationUri, l10n);

    final params = await receiver.waitForRedirect(l10n);
    final error = params['error'];
    if (error != null) {
      throw LoginCancelled(params['error_description'] ?? error);
    }
    final code = params['code'];
    final state = params['state'];
    if (code == null || state == null) {
      throw LoginCancelled(l10n.authMissingAuthCode);
    }
    await client.oidcLogin(session: session, code: code, state: state);
  } finally {
    await receiver.close();
  }
}

/// 従来の SSO（m.login.sso → m.login.token）でログインする。
Future<void> loginWithSso(
  Client client,
  AppLocalizations l10n, {
  String? identityProviderId,
}) async {
  final receiver = await LoopbackReceiver.start(path: '/sso');
  try {
    final hs = client.homeserver!;
    final ssoPath = identityProviderId == null
        ? '/_matrix/client/v3/login/sso/redirect'
        : '/_matrix/client/v3/login/sso/redirect/${Uri.encodeComponent(identityProviderId)}';
    final url = hs.replace(
      path: '${hs.path}$ssoPath',
      queryParameters: {'redirectUrl': receiver.redirectUri.toString()},
    );
    await _openBrowser(url, l10n);
    final params = await receiver.waitForRedirect(l10n);
    final token = params['loginToken'];
    if (token == null) throw LoginCancelled(l10n.authMissingLoginToken);
    await client.login(
      LoginType.mLoginToken,
      token: token,
      initialDeviceDisplayName: defaultDeviceName(),
    );
  } finally {
    await receiver.close();
  }
}

/// パスワードでログインする。
Future<void> loginWithPassword(
  Client client,
  String user,
  String password,
) async {
  await client.login(
    LoginType.mLoginPassword,
    identifier: AuthenticationUserIdentifier(user: user.trim()),
    password: password,
    initialDeviceDisplayName: defaultDeviceName(),
  );
}

String defaultDeviceName() {
  final os = Platform.isAndroid
      ? 'Android'
      : Platform.isWindows
      ? 'Windows'
      : Platform.isMacOS
      ? 'macOS'
      : Platform.isLinux
      ? 'Linux'
      : Platform.operatingSystem;
  return '${AppConfig.appName} ($os)';
}
