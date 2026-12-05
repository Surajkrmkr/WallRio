import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/model/wall_rio_model.dart';

class MacOSWallpaperAccess {
  static bool isLocked(Walls wall) => wall.isPremium && !UserProfile.plusMember;

  static String previewUrl(Walls wall) {
    if (isLocked(wall)) return wall.thumbnail;
    return wall.url.isNotEmpty ? wall.url : wall.thumbnail;
  }

  static String thumbnailUrl(Walls wall) => wall.thumbnail.isNotEmpty
      ? wall.thumbnail
      : isLocked(wall)
      ? ''
      : wall.url;
}
