import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

class CommonSetting extends StatefulWidget {
  const CommonSetting({
    super.key,
    required this.settingType,
    this.showAppBar = true,
  });

  final bool showAppBar;
  final SettingType settingType;

  @override
  State<CommonSetting> createState() => _CommonSettingState();
}

class _CommonSettingState extends State<CommonSetting> {
  late EdgeInsets padding;
  late List<SettingsModel> settings;

  void _initSetting() {
    settings = widget.settingType.settings;
  }

  @override
  void initState() {
    super.initState();
    _initSetting();
  }

  @override
  void didUpdateWidget(CommonSetting oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settingType != oldWidget.settingType) {
      _initSetting();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding = MediaQuery.viewPaddingOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final showAppBar = widget.showAppBar;
    return SimpleScaffold(
      appBar: showAppBar ? AppBar(title: Text(widget.settingType.title)) : null,
      body: ValueListenableBuilder<int>(
        valueListenable: GlassEffect.revision,
        builder: (context, _, _) {
          if (!GlassEffect.isActive || settings.isEmpty) {
            return ListView.builder(
              key: ValueKey(widget.settingType),
              padding: EdgeInsets.only(
                left: showAppBar ? padding.left : 0,
                right: showAppBar ? padding.right : 0,
                bottom: padding.bottom + 100,
              ),
              itemCount: settings.length,
              itemBuilder: (context, index) => settings[index].widget,
            );
          }
          // iOS grouped-settings pattern from the reference package: rows sit
          // on one flat inset card (readable, no shader cost), while the
          // switches on top stay lifted glass lenses.
          return ListView(
            key: ValueKey(widget.settingType),
            padding: EdgeInsets.only(
              left: (showAppBar ? padding.left : 0) + 12,
              right: (showAppBar ? padding.right : 0) + 12,
              top: 8,
              bottom: padding.bottom + 100,
            ),
            children: [
              GlassContainer.card(
                surfaceStyle: GlassSurfaceStyle.solid,
                padding: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [for (final setting in settings) setting.widget],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
