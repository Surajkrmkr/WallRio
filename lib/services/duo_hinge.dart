import 'dart:io';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

enum HingeStatus { unknown, closed, partiallyOpen, fullyOpen }

/// The iPhone Duo hinge from UIKit's UIHingeInteraction (iOS 27.1+), bridged
/// in AppDelegate.swift. Stays null on devices without a hinge.
class DuoHinge {
  DuoHinge._();

  static final state = ValueNotifier<({HingeStatus status, double angle})?>(
    null,
  );

  /// The crease as a Flutter hinge, in the coordinates of the app content
  /// (which sits right of any left safe-area inset).
  ///
  /// The inner display is two cover-sized halves, so the crease runs through
  /// the middle of the full screen: vertical in landscape, horizontal in
  /// portrait.
  static DisplayFeature fold(MediaQueryData mq) {
    final size = mq.size;
    final landscape = size.width > size.height;
    final bounds = landscape
        ? Rect.fromLTWH(size.width / 2 - mq.padding.left, 0, 0, size.height)
        : Rect.fromLTWH(0, size.height / 2, size.width, 0);
    return DisplayFeature(
      bounds: bounds,
      type: DisplayFeatureType.hinge,
      state: DisplayFeatureState.postureHalfOpened,
    );
  }

  static void start() {
    if (!Platform.isIOS) return;
    const EventChannel('wallrio/hinge').receiveBroadcastStream().listen((
      event,
    ) {
      final map = Map<String, Object?>.from(event as Map);
      final status = HingeStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => HingeStatus.unknown,
      );
      state.value = (status: status, angle: (map['angle'] as num).toDouble());
    }, onError: (_) {});
  }
}
