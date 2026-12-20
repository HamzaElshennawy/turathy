import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:turathy/src/features/main_screen.dart';

import '../../../../../../core/constants/app_functions/app_functions.dart';
import '../../../../../../core/constants/app_sizes.dart';
import '../../../../../../core/constants/app_strings/app_strings.dart';
import '../../../../../auctions/data/auctions_repository.dart';
import '../../../category_hub/category_auction_tile.dart';

class LiveAuctionsWidget extends ConsumerWidget {
  const LiveAuctionsWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsListValue = ref.watch(homeLiveAuctionsProvider);
    return productsListValue.when(
      data: (data) {
        if (data.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LiveAuctionsHeader(),
            gapH24,
            SizedBox(
              height: 280,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemExtent: AppFunctions.isMobile(context: context)
                    ? MediaQuery.of(context).size.width * .7
                    : (MediaQuery.of(context).orientation ==
                              Orientation.landscape
                          ? 290
                          : 300),
                itemCount: data.length,
                itemBuilder: (BuildContext context, int index) {
                  final product = data[index];
                  return CategoryAuctionTile(auction: product);
                },
              ),
            ),
            gapH20,
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: Sizes.p8),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (error, stackTrace) => Padding(
        padding: const EdgeInsets.only(bottom: Sizes.p8),
        child: Text(AppStrings.checkInternetConnection.tr()),
      ),
    );
  }
}

class _LiveAuctionsHeader extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          AppStrings.liveAuctions.tr(),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
        TextButton(
          onPressed: () {
            ref.read(mainScreenTabIndexProvider.notifier).state = 1;
          },
          child: Text(
            AppStrings.more.tr(),
            style: TextStyle(
              fontSize: 16,
              decoration: TextDecoration.underline,
              color: Theme.of(context).primaryColor,
              letterSpacing: 1.2,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}
