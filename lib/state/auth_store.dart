import 'package:flutter/foundation.dart';
import '../core/models/social_models.dart';
import '../core/network/bili_api_account.dart';
import '../core/network/bili_api_interactions.dart';
import '../core/network/bili_http.dart';
import '../core/network/passport_client.dart';
import '../core/network/wbi_signer.dart';
import '../core/storage/blocklist_store.dart';
import '../core/storage/secure_store.dart';

class AuthStore extends ChangeNotifier {
  static final AuthStore shared = AuthStore._();
  AuthStore._();

  UserProfile? _profile;
  bool _restoring = false;
  UnreadCounts _unread = const UnreadCounts();

  UserProfile? get profile => _profile;
  bool get isLoggedIn => _profile != null;
  bool get isRestoring => _restoring;
  UnreadCounts get unread => _unread;

  Future<void> restore() async {
    _restoring = true;
    notifyListeners();
    try {
      final cookie = await SecureStore.load(SecureStore.loginCookieKey);
      if (cookie != null && cookie.isNotEmpty) {
        BiliHttp.shared.setLoginCookie(cookie);
        await refreshProfile();
      }
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  Future<void> completeLogin(String cookie) async {
    await SecureStore.save(SecureStore.loginCookieKey, cookie);
    BiliHttp.shared.setLoginCookie(cookie);
    WBISigner.shared.invalidate();
    await refreshProfile();
  }

  Future<void> refreshProfile() async {
    try {
      final p = await BiliApiAccount.navProfile();
      if (p == null) {
        await logout(revokeRemote: false);
        return;
      }
      _profile = p;
      notifyListeners();
      refreshUnread();
      _syncBlacklist();
    } on APIError catch (e) {
      if (e.code == -101) {
        await logout(revokeRemote: false);
      }
    } catch (_) {}
  }

  Future<void> refreshUnread() async {
    if (!isLoggedIn) return;
    _unread = await BiliApiInteractions.unreadCounts();
    notifyListeners();
  }

  Future<void> _syncBlacklist() async {
    if (!isLoggedIn) return;
    try {
      final blacks = await BiliApiInteractions.blacklist();
      BlocklistStore.shared.replaceBlockedMids(blacks.map((e) => e.mid));
    } catch (_) {}
  }

  Future<void> logout({bool revokeRemote = true}) async {
    final prev = BiliHttp.shared.loginCookie;
    BiliHttp.shared.setLoginCookie(null);
    WBISigner.shared.invalidate();
    _profile = null;
    _unread = const UnreadCounts();
    BlocklistStore.shared.resetOnLogout();
    notifyListeners();
    await SecureStore.delete(SecureStore.loginCookieKey);
    if (revokeRemote && prev.isNotEmpty) {
      await PassportClient.shared.revokeCookie(prev);
    }
  }
}
