import '../../../core/constants/app_strings/app_strings.dart';

/// Picks the sentence key for the channel the server actually used.
String otpDeliveryMessageKey({String? deliveryMethod, String? fallbackMethod}) {
  if (deliveryMethod == 'email') return AppStrings.otpWillBeSentByEmail;
  if (deliveryMethod == 'whatsapp' && fallbackMethod == 'sms') {
    return AppStrings.otpWillBeSentByWhatsappWithSmsFallback;
  }
  if (deliveryMethod == 'whatsapp') return AppStrings.otpWillBeSentByWhatsapp;
  return AppStrings.otpWillBeSentBySms;
}
