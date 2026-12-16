import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_info.dart';

/// Test switch. Default is FALSE (Pro locked), so a normal/release build is always safe.
/// To unlock everything while testing:  flutter run --dart-define=UNLOCK_ALL=true
/// (CI: run the workflow manually with the "unlock_all" box ticked.)
const bool kUnlockAllForTesting = bool.fromEnvironment('UNLOCK_ALL');

/// Windows: the Microsoft Store purchase is not wired yet, so Pro could never be bought there.
/// While this is true, Windows builds include ALL features (do not advertise Pro on the Windows listing).
/// Set to false ONLY after you implement the Store add-on purchase inside ProService.
const bool kWindowsAllFree = true;

/// If the store stops reporting a purchase (refund or chargeback), Pro can be switched off again.
/// 0 = never revoke (default, safest: a bug here would lock out PAYING users).
/// N > 0 = revoke after the purchase is missing on N consecutive app launches while billing is
/// reachable. Test on a Play testing track (buy, refund, relaunch) before enabling.
const int kRevokeAfterMissedChecks = 0;

/// Non-consumable in-app product id. Create it as an ACTIVE in-app product in Play Console.
const String kProProductId = 'pro_unlock';

class ProService extends ChangeNotifier {
  static late ProService I;
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  final SharedPreferences _sp;
  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  bool _owned;
  bool _billingReady = false;
  bool _seenOwnedThisLaunch = false;
  ProductDetails? _product;
  late Future<void> ready;

  ProService._(this._sp, this._owned);

  bool get windowsFree => Platform.isWindows && kWindowsAllFree;
  bool get isPro => kUnlockAllForTesting || windowsFree || _owned;
  String get price => _product?.price ?? '';

  /// Returns immediately; billing connects in the background so app start is never blocked.
  static Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    I = ProService._(sp, sp.getBool('pro') ?? false);
    I.ready = I._start();
  }

  void _toast(String m) =>
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(m)));

  Future<void> _start() async {
    if (!Platform.isAndroid) return; // Windows Store purchase: see kWindowsAllFree
    try {
      _billingReady =
          await _iap.isAvailable().timeout(const Duration(seconds: 8));
      if (!_billingReady) return;
      _sub = _iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      final r = await _iap.queryProductDetails({kProProductId});
      if (r.productDetails.isNotEmpty) {
        _product = r.productDetails.first;
        notifyListeners();
      }
      await _iap.restorePurchases();
      if (kRevokeAfterMissedChecks > 0 && _owned && _product != null) {
        await Future.delayed(const Duration(seconds: 8));
        if (!_seenOwnedThisLaunch) {
          final misses = (_sp.getInt('pro_misses') ?? 0) + 1;
          await _sp.setInt('pro_misses', misses);
          if (misses >= kRevokeAfterMissedChecks) {
            _owned = false;
            await _sp.setBool('pro', false);
            notifyListeners();
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final pd in list) {
      if (pd.productID == kProProductId) {
        if (pd.status == PurchaseStatus.purchased ||
            pd.status == PurchaseStatus.restored) {
          if (!_owned) _toast('Pro unlocked. Thank you!');
          _owned = true;
          _seenOwnedThisLaunch = true;
          await _sp.setBool('pro', true);
          await _sp.setInt('pro_misses', 0);
        } else if (pd.status == PurchaseStatus.pending) {
          _toast('Purchase pending. Pro unlocks when payment completes.');
        } else if (pd.status == PurchaseStatus.canceled) {
          _toast('Purchase cancelled.');
        } else if (pd.status == PurchaseStatus.error) {
          _toast('Purchase failed: ${pd.error?.message ?? 'unknown error'}');
        }
      }
      if (pd.pendingCompletePurchase) await _iap.completePurchase(pd);
    }
    notifyListeners();
  }

  /// Returns an error message to show the user, or null if the purchase sheet was started.
  Future<String?> buy() async {
    if (!Platform.isAndroid) {
      return windowsFree ? null : 'Purchases are not available on this platform yet.';
    }
    try {
      await ready.timeout(const Duration(seconds: 10));
    } catch (_) {}
    if (!_billingReady) {
      return 'Google Play billing is not available. Install the app from Google Play '
          '(a testing track works) and sign in to your Google account.';
    }
    final d = _product;
    if (d == null) {
      return 'The Pro product "$kProProductId" was not found. Create it as an active '
          'in-app product in Play Console and install the app from a Play testing track.';
    }
    try {
      final started =
          await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: d));
      return started ? null : 'Could not start the purchase.';
    } catch (e) {
      return 'Could not start the purchase: $e';
    }
  }

  Future<String?> restore() async {
    if (!Platform.isAndroid || !_billingReady) return 'Nothing to restore here.';
    try {
      await _iap.restorePurchases();
      return null;
    } catch (e) {
      return 'Could not restore purchases: $e';
    }
  }
}

class Paywall {
  /// Returns true if the feature may be used right now.
  static Future<bool> require(BuildContext context, String feature) async {
    final pro = ProService.I;
    if (pro.isPro) return true;
    final messenger = ScaffoldMessenger.of(context);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$kAppName Pro'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$feature is part of Pro: one payment, no subscription, no ads.'),
            const SizedBox(height: 12),
            const Text('Pro includes:\n'
                '• 4K recording\n'
                '• Phone / browser remote control\n'
                '• Windows overlay + global hotkeys\n'
                '• PDF and DOCX import\n'
                '• Caption (.srt) export'),
            const SizedBox(height: 12),
            const Text(kRefundNotice,
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            if (!Platform.isAndroid)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Purchases are not available on this platform yet.'),
              ),
          ],
        ),
        actions: [
          if (Platform.isAndroid)
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'restore'),
                child: const Text('Restore')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          if (Platform.isAndroid)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'buy'),
              child: Text(
                  pro.price.isEmpty ? 'Unlock Pro' : 'Unlock Pro · ${pro.price}'),
            ),
        ],
      ),
    );
    String? err;
    if (action == 'buy') err = await pro.buy();
    if (action == 'restore') err = await pro.restore();
    if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
    return pro.isPro;
  }
}
