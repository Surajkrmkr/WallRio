/// The short payment line shown under the buy button on the paywall.
///
/// Google Play offers different ways to pay in different countries, so the
/// line must not promise a method that is not there. The store currency is the
/// most reliable sign of the Play country (the phone language is not).
///
/// Only methods Play itself shows in that country are named: UPI in India and
/// Pix in Brazil. Everywhere else the line stays generic.
class PaymentHint {
  PaymentHint._();

  static const String generic = 'Secure payment';

  /// [currencyCode] is the ISO code of the product price, e.g. `INR`.
  static String forCurrency(String? currencyCode) {
    switch ((currencyCode ?? '').toUpperCase()) {
      case 'INR':
        return 'Pay with UPI or card';
      case 'BRL':
        return 'Pay with Pix or card';
      default:
        return generic;
    }
  }
}
