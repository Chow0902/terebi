import '../models/social_models.dart';
import '../utils/bili_url.dart';
import '../utils/formatters.dart';
import 'bili_http.dart';

class BiliApiAccount {
  BiliApiAccount._();

  static Future<UserProfile?> navProfile() async {
    final env = await BiliHttp.shared.getEnvelope('/x/web-interface/nav');
    final code = Formatters.flexibleInt(env['code']);
    if (code != 0) return null;
    final data = env['data'];
    if (data is! Map<String, dynamic>) return null;
    if (data['isLogin'] != true) return null;
    final mid = Formatters.flexibleInt(data['mid']);
    final uname = (data['uname'] ?? '').toString();
    if (mid <= 0 || uname.isEmpty) return null;

    int follower = Formatters.flexibleInt(data['follower']);
    int following = Formatters.flexibleInt(data['following']);
    try {
      final stat = await BiliHttp.shared.getData('/x/web-interface/nav/stat');
      if (stat is Map<String, dynamic>) {
        follower = Formatters.flexibleInt(stat['follower']);
        following = Formatters.flexibleInt(stat['following']);
      }
    } catch (_) {}

    final vipText =
        (data['vip_label'] as Map<String, dynamic>?)?['text']?.toString();
    final vipStatus = Formatters.flexibleInt(data['vipStatus']);
    String? vipLabel;
    if (vipText != null && vipText.isNotEmpty) {
      vipLabel = vipText;
    } else if (vipStatus > 0) {
      vipLabel = '大会员';
    }

    final levelInfo = data['level_info'] as Map<String, dynamic>?;
    return UserProfile(
      mid: mid,
      uname: uname,
      face: BiliUrl.image(data['face']?.toString(), thumbnailWidth: 240),
      money: (data['money'] is num) ? (data['money'] as num).toDouble() : 0,
      vipLabel: vipLabel,
      follower: follower,
      following: following,
      level: Formatters.flexibleInt(levelInfo?['current_level']),
    );
  }
}
