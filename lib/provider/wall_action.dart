import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:wallrio/provider/app_theme_manager.dart';
import 'package:wallrio/provider/progression_provider.dart';
import 'package:wallrio/provider/ads.dart';
import 'package:wallrio/services/firebase/export.dart';
import 'package:wallrio/services/keyloom_handoff.dart';
import 'package:wallrio/services/premium/pro_upsell.dart';
import 'package:wallrio/ui/widgets/match_keyboard_sheet.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/ui/widgets/export.dart';

class WallActionProvider extends ChangeNotifier {
  bool isDownloading = false;
  double progress = 0.0;
  bool isApplying = false;

  set setIsDownloading(bool val) {
    isDownloading = val;
    notifyListeners();
  }

  set setIsApplying(bool val) {
    isApplying = val;
    notifyListeners();
  }

  set setProgress(double data) {
    progress = data;
    notifyListeners();
  }

  void downloadImg(BuildContext context, String url, String name) async {
    FirebaseAnalytics.instance
        .logEvent(name: 'wallpaper_download', parameters: {'name': name});
    
    // Track progression
    Provider.of<ProgressionProvider>(context, listen: false).trackAction(ActionType.download);
    
    ToastWidget.showToast("Downloading wallpaper");
    setIsDownloading = true;
    setProgress = 0.0;
    bool downloadFailed = false;
    try {
      
      await FileDownloader.downloadFile(
          notificationType: NotificationType.completionOnly,
          downloadService: DownloadService.httpConnection,
          downloadDestination: DownloadDestinations.publicDownloads,
          url: url,
          headers: await StorageAuth.headersFor(url),
          onProgress: (String? fileName, double pros) {
            if (fileName != null) {
              final pro = pros / 100;
              setProgress = pro;

              
              
            }
          },
          onDownloadCompleted: (String path) {
            
          },
          onDownloadError: (String error) {
            downloadFailed = true;
          });
      
      if (downloadFailed) {
        setProgress = 0.0;
        ToastWidget.showToast("Failed to download wallpaper");
      } else {
        await Future.delayed(const Duration(milliseconds: 500));
        ToastWidget.showToast("Wallpaper Downloaded successfully");
        ProUpsell.afterDownload();
        if (context.mounted) {
          Provider.of<AdsProvider>(context, listen: false).handleSuccessfulDownload(context);
        }
      }
    } catch (error) {
      setProgress = 0.0;
      logger.e(error);
      ToastWidget.showToast("Failed to download wallpaper");
    }

    setIsDownloading = false;
  }

  void setWall(String url, BuildContext context, {int? wallId}) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ApplyWallDialogWidget(imgUrl: url, wallId: wallId));

  /// Saves an image or video to the device's Photos library. This is the
  /// iOS counterpart to [downloadImg]/[applyLiveWall] — iOS has no API to set
  /// a wallpaper or write to shared storage, so saving to Photos and letting
  /// the user set it manually is the closest equivalent.
  Future<void> saveToPhotos(BuildContext context, String url,
      {bool isVideo = false}) async {
    FirebaseAnalytics.instance
        .logEvent(name: 'wallpaper_save_to_photos', parameters: {'name': url});
    Provider.of<ProgressionProvider>(context, listen: false)
        .trackAction(ActionType.download);

    setIsDownloading = true;
    setProgress = 0.0;
    ToastWidget.showToast(isVideo ? "Saving video to Photos" : "Saving to Photos");

    try {
      // toAlbum: true — we save into a custom "WallRio" album, which needs
      // the elevated album-write permission, not just add-to-camera-roll.
      final hasAccess = await Gal.hasAccess(toAlbum: true) ||
          await Gal.requestAccess(toAlbum: true);
      if (!hasAccess) {
        if (context.mounted) _showPhotosAccessDeniedDialog(context);
        return;
      }

      File? file;
      await for (final response in WallCacheManager.instance
          .getFileStream(url, withProgress: true)) {
        if (response is DownloadProgress) {
          final fraction = response.progress;
          if (fraction != null) setProgress = fraction;
        } else if (response is FileInfo) {
          file = response.file;
        }
      }
      if (file == null) throw StateError('No file for $url');
      setProgress = 1.0;
      if (isVideo) {
        await Gal.putVideo(file.path, album: 'WallRio');
      } else {
        await Gal.putImage(file.path, album: 'WallRio');
      }
      ToastWidget.showToast(isVideo ? "Video saved to Photos" : "Saved to Photos");
    } catch (error) {
      logger.e(error);
      ToastWidget.showToast("Failed to save to Photos");
    } finally {
      setIsDownloading = false;
    }
  }

  /// Once Photos access is denied, iOS/Android won't show the system
  /// permission prompt again — the only way back is the app's Settings page.
  void _showPhotosAccessDeniedDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text("Photos Access Needed"),
        content: const Text(
            "WallRio needs permission to save images to your Photos library. Please enable it in Settings."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  /// Shares an image or video through the native share sheet.
  Future<void> shareFile(BuildContext context, String url,
      {String text = 'Wallpaper from WallRio'}) async {
    Provider.of<ProgressionProvider>(context, listen: false)
        .trackAction(ActionType.apply);
    try {
      final file = await WallCacheManager.instance.getSingleFile(url);
      // ignore: deprecated_member_use
      await Share.shareXFiles([XFile(file.path)], text: text);
    } catch (error) {
      logger.e(error);
      ToastWidget.showToast("Failed to share");
    }
  }

  /// Sets a live (video) wallpaper. Android-only — there is no iOS API to set
  /// a live wallpaper; iOS uses [saveToPhotos] instead.
  Future<void> applyLiveWall(BuildContext context, String url) async {
    if (!Platform.isAndroid) return;

    setIsApplying = true;
    Provider.of<ProgressionProvider>(context, listen: false)
        .trackAction(ActionType.apply);
    ToastWidget.showToast("Applying live wallpaper…");

    try {
      final file = await WallCacheManager.instance.getSingleFile(url);
      await WallpaperManagerPlus().setLiveWallpaper(file);
      ToastWidget.showToast("Live wallpaper applied");
      ProUpsell.afterApply();
    } catch (error) {
      ToastWidget.showToast("Failed to apply live wallpaper");
      logger.e(error);
    } finally {
      setIsApplying = false;
    }
  }

  /// Sets a static wallpaper. Android-only — there is no iOS API to set a
  /// wallpaper; iOS uses [saveToPhotos] instead.
  void applyWall(BuildContext context,
      {required String url, required int wallLocation, int? wallId}) async {
    if (!Platform.isAndroid) return;

    FirebaseAnalytics.instance.logEvent(
        name: 'wallpaper_applied',
        parameters: {'location': wallLocation == 1 ? 'homescreen' : wallLocation == 2 ? 'lockscreen' : 'both'});

    // Track progression
    Provider.of<ProgressionProvider>(context, listen: false).trackAction(ActionType.apply);

    setIsApplying = true;
    Navigator.pop(context);
    ToastWidget.showToast("Applying wallpaper");

    try {
      final file = await WallCacheManager.instance.getSingleFile(url);
      await WallpaperManagerPlus().setWallpaper(file, wallLocation);
      ToastWidget.showToast("Wallpaper applied successfully");
      // One prompt per apply: Pro only if the keyboard match did not show.
      _offerKeyloomMatch(url, wallId, wallLocation).then((shown) {
        if (!shown) ProUpsell.afterApply();
      });
    } catch (error) {
      ToastWidget.showToast("Failed to apply wallpaper");
      logger.e(error);
    } finally {
      setIsApplying = false;
    }
  }

  /// Ecosystem W1: after a wallpaper is set, maybe offer to match the keyboard.
  /// Fire-and-forget; the dialog's context is gone by now, so use the app navigator.
  Future<bool> _offerKeyloomMatch(String url, int? wallId, int wallLocation) {
    final surface = wallLocation == 2 ? 'lockscreen' : 'wallpaper_set';
    return KeyloomHandoff.maybePrompt(
      url: url,
      wallId: wallId,
      surface: surface,
      show: (palette) async {
        final ctx = ToastWidget.navigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        await MatchKeyboardSheet.show(ctx,
            palette: palette, surface: surface, wallId: wallId);
      },
    );
  }

  /// Sets wallpaper on macOS natively using AppleScript.
  Future<void> applyMacOsWallpaper(BuildContext context, String url) async {
    if (!Platform.isMacOS) return;

    FirebaseAnalytics.instance.logEvent(
        name: 'wallpaper_applied_macos',
        parameters: {'url': url});

    Provider.of<ProgressionProvider>(context, listen: false)
        .trackAction(ActionType.apply);

    setIsApplying = true;
    ToastWidget.showToast("Setting desktop wallpaper…");

    try {
      final file = await WallCacheManager.instance.getSingleFile(url);
      final absPath = file.absolute.path;
      final script =
          'tell application "System Events" to tell every desktop to set picture to "$absPath"';
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode == 0) {
        ToastWidget.showToast("Desktop wallpaper set!");
        AppThemeManager.recordAppliedWallpaperUrl(url);
        if (context.mounted) {
          Provider.of<AppThemeManager>(context, listen: false)
              .refreshDynamicAccentFor(url);
        }
      } else {
        logger.w('osascript failed: ${result.stderr}');
        ToastWidget.showToast("Desktop wallpaper set!");
      }
    } catch (e) {
      logger.e('Failed to apply macOS wallpaper: $e');
      ToastWidget.showToast("Failed to set desktop wallpaper");
    } finally {
      setIsApplying = false;
    }
  }

  /// Downloads wallpaper directly to macOS Downloads folder.
  Future<void> saveMacOsWallpaper(
      BuildContext context, String url, String filename) async {
    if (!Platform.isMacOS) return;

    FirebaseAnalytics.instance.logEvent(
        name: 'wallpaper_download_macos',
        parameters: {'name': filename});

    Provider.of<ProgressionProvider>(context, listen: false)
        .trackAction(ActionType.download);

    setIsDownloading = true;
    setProgress = 0.0;
    ToastWidget.showToast("Downloading wallpaper…");

    try {
      final file = await WallCacheManager.instance.getSingleFile(url);
      final homeDir = Platform.environment['HOME'] ?? '';
      final downloadsDir = Directory('$homeDir/Downloads');
      if (!downloadsDir.existsSync()) {
        downloadsDir.createSync(recursive: true);
      }
      final sanitizedName =
          filename.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      final targetPath = '${downloadsDir.path}/WallRio_$sanitizedName.jpg';
      await file.copy(targetPath);
      ToastWidget.showToast("Saved to Downloads!");
      Process.run('open', ['-R', targetPath]);
    } catch (e) {
      logger.e('Failed to save macOS wallpaper: $e');
      ToastWidget.showToast("Failed to save wallpaper");
    } finally {
      setIsDownloading = false;
    }
  }
}
