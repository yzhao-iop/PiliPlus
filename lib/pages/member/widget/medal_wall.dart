import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_option_row.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/data.dart';
import 'package:PiliPlus/pages/member/widget/medal_widget.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MedalWall extends StatelessWidget {
  const MedalWall({super.key, required this.response});

  final MedalWallData response;

  @override
  Widget build(BuildContext context) {
    return GlassAdaptive(
      material: (context) => GlassAlertDialog(
        clipBehavior: .hardEdge,
        title: const Text('粉丝勋章墙'),
        contentPadding: const .symmetric(vertical: 16),
        constraints: const BoxConstraints.tightFor(width: 380),
        content: _content(context),
      ),
      glass: (context) => GlassAlertDialog(
        contentPadding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 380),
        content: GlassDialogBody(
          title: '粉丝勋章墙',
          onCancel: Get.back,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: _content(context, glass: true),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, {bool glass = false}) {
    final colorScheme = ColorScheme.of(context);
    return CustomScrollView(
      shrinkWrap: true,
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: NetworkImgLayer(
              src: response.icon,
              width: 50,
              height: 50,
              type: .avatar,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const .only(top: 5),
            child: Center(child: Text(response.name!)),
          ),
        ),
        SliverToBoxAdapter(
          child: Center(
            child: Padding(
              padding: const .only(top: 5, bottom: 8),
              child: Text.rich(
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
                TextSpan(
                  children: [
                    const TextSpan(text: '共拥有 '),
                    TextSpan(
                      text: response.count.toString(),
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.primary,
                      ),
                    ),
                    const TextSpan(text: ' 枚粉丝勋章'),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: response.list!.length,
          itemBuilder: (context, index) {
            final item = response.list![index];
            final uinfoMedal = item.uinfoMedal!;
            final isLiving = item.liveStatus == 1;
            void onTap() {
              if (isLiving) {
                PiliScheme.routePushFromUrl(item.link!);
              } else {
                PageUtils.toDupNamed('/member?mid=${uinfoMedal.ruid}');
              }
            }

            final avatar = PendantAvatar(
              item.targetIcon,
              size: 38,
              officialType: switch (item.official) {
                1 => 0,
                2 => 1,
                _ => null,
              },
              onTap: isLiving
                  ? () => PageUtils.toDupNamed('/member?mid=${uinfoMedal.ruid}')
                  : null,
            );
            final name = Flexible(
              child: Text(
                item.targetName!,
                maxLines: 1,
                overflow: .ellipsis,
                style: const TextStyle(height: 1, fontSize: 14),
              ),
            );
            final livingChart = isLiving
                ? Padding(
                    padding: const .only(left: 4),
                    child: Image.asset(
                      Assets.livingChart,
                      height: 16,
                      cacheHeight: 16.cacheSize(context),
                      color: colorScheme.primary,
                    ),
                  )
                : null;
            final medal = Padding(
              padding: const .only(left: 8),
              child: MedalWidget.fromMedalInfo(medal: uinfoMedal),
            );
            final wearingChip = item.medalInfo!.wearingStatus == 1
                ? Container(
                    padding: const .symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: const .all(.circular(3)),
                      color: colorScheme.btnColor,
                    ),
                    child: const Text(
                      '佩戴中',
                      style: TextStyle(
                        height: 1,
                        fontSize: 10,
                        color: Colors.white,
                      ),
                      strutStyle: StrutStyle(
                        height: 1,
                        leading: 0,
                        fontSize: 10,
                      ),
                    ),
                  )
                : null;

            if (glass) {
              return GlassOptionRow(
                onPressed: onTap,
                child: Row(
                  children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          name,
                          ?livingChart,
                          medal,
                        ],
                      ),
                    ),
                    ?wearingChip,
                  ],
                ),
              );
            }
            return ListTile(
              onTap: onTap,
              visualDensity: .comfortable,
              leading: avatar,
              title: Row(
                children: [
                  name,
                  ?livingChart,
                  medal,
                ],
              ),
              trailing: wearingChip,
            );
          },
        ),
      ],
    );
  }
}
