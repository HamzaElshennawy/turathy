import 'package:flutter_test/flutter_test.dart';
import 'package:turathy/src/core/constants/app_strings/app_strings.dart';
import 'package:turathy/src/features/authintication/presentation/otp_delivery_message.dart';

void main() {
  test('email, sms, and whatsapp each keep their own sentence', () {
    expect(
      otpDeliveryMessageKey(deliveryMethod: 'email'),
      AppStrings.otpWillBeSentByEmail,
    );
    expect(
      otpDeliveryMessageKey(deliveryMethod: 'sms'),
      AppStrings.otpWillBeSentBySms,
    );
    expect(
      otpDeliveryMessageKey(deliveryMethod: 'whatsapp', fallbackMethod: 'sms'),
      AppStrings.otpWillBeSentByWhatsappWithSmsFallback,
    );
    expect(
      otpDeliveryMessageKey(deliveryMethod: 'whatsapp'),
      AppStrings.otpWillBeSentByWhatsapp,
    );
    expect(otpDeliveryMessageKey(), AppStrings.otpWillBeSentBySms);
  });
}
