import 'package:chat_bot/base.dart';
import 'package:chat_bot/base/providers.dart';
import 'package:chat_bot/base/theme.dart';
import 'package:chat_bot/module/prompt/prompt_viewmodel.dart';
import 'package:flutter/cupertino.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../hive_bean/local_chat_history.dart';
import '../claude/app_theme.dart';

/// Pilihan warna utama (sama dengan sebelumnya).
const List<Color> _kAccentChoices = <Color>[
  Color(0xFFFF8205),
  Color(0xFFFA500F),
  Color(0xFFFFB35C),
  Color(0xFFE2542A),
  Color(0xFF0A66D8),
  Color(0xFF00D66F),
];

class SettingPage extends ConsumerStatefulWidget {
  const SettingPage({super.key});

  @override
  ConsumerState createState() => _SettingPageState();
}

class _SettingPageState extends ConsumerState<SettingPage> {
  /// Nilai sementara slider saat digeser; disimpan ke Hive hanya saat lepas.
  double? _dragTemperature;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      ref.read(versionProvider.notifier).state =
          '${info.version} (${info.buildNumber})';
    } catch (_) {}
  }

  String _themeName(int item) {
    switch (item) {
      case 0:
        return S.current.theme_normal;
      case 1:
        return S.current.theme_dark;
      case 2:
        return S.current.theme_auto;
      default:
        return '';
    }
  }

  Future<void> _pickLanguage() async {
    final AppColors c = AppColors.of(context);
    final String current = ref.read(globalLanguageProvider);
    final List<Locale> options = <Locale>[
      const Locale('auto'),
      ...S.delegate.supportedLocales,
    ];
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [c.shadowFloat],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      S.current.language,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.textTitle,
                      ),
                    ),
                  ),
                ),
                for (final Locale l in options)
                  InkWell(
                    onTap: () => Navigator.of(ctx).pop(l.languageCode),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              getLocaleNameByCode(l.languageCode),
                              style: TextStyle(
                                fontSize: 16,
                                color: c.textPrimary,
                                fontWeight: l.languageCode == current
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (l.languageCode == current)
                            Icon(Icons.check_rounded,
                                size: 20, color: c.accent),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    ref.read(globalLanguageProvider.notifier).change(picked);
    ref.read(promptListProvider.notifier).load();
  }

  Future<void> _open(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    final String language = ref.watch(globalLanguageProvider);
    final String version = ref.watch(versionProvider);
    final bool autoTitle = ref.watch(autoGenerateTitleProvider);
    final String temperatureText = ref.watch(defaultTemperatureProvider);
    ref.watch(themeProvider);
    final int themeIndex = ref.read(themeProvider.notifier).type.index;
    final Color primary = ref.watch(primaryColorProvider);
    final double temperature = _dragTemperature ??
        (double.tryParse(temperatureText) ?? 0.5).clamp(0.0, 2.0).toDouble();

    return Scaffold(
      backgroundColor: c.bgBase,
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(
              AppDims.screenPaddingH, 12, AppDims.screenPaddingH, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
              child: Text(
                S.current.home_setting,
                style: TextStyle(
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: c.textTitle,
                ),
              ),
            ),
            _AppCard(version: version),
            const SizedBox(height: 20),
            _SectionLabel(S.current.other_set),
            _Group(children: [
              _SettingRow(
                icon: Icons.auto_awesome_outlined,
                title: S.current.auto_title,
                trailing: Switch.adaptive(
                  activeColor: c.accent,
                  value: autoTitle,
                  onChanged: (v) =>
                      ref.read(autoGenerateTitleProvider.notifier).change(v),
                ),
                onTap: () => ref
                    .read(autoGenerateTitleProvider.notifier)
                    .change(!autoTitle),
              ),
              if (Platform.isMacOS || Platform.isIOS)
                _SettingRow(
                  icon: Icons.cloud_outlined,
                  title: "iCloud ${S.current.sync}${S.current.servers}",
                  trailing: Consumer(builder: (context, ref, _) {
                    final bool on = ref.watch(openICloudProvider);
                    return Switch.adaptive(
                      activeColor: AppColors.of(context).accent,
                      value: on,
                      onChanged: (v) =>
                          ref.read(openICloudProvider.notifier).change(v),
                    );
                  }),
                ),
              _TemperatureRow(
                value: temperature,
                onChanged: (v) => setState(() => _dragTemperature = v),
                onChangeEnd: (v) {
                  ref
                      .read(defaultTemperatureProvider.notifier)
                      .change(v.toStringAsFixed(1));
                  setState(() => _dragTemperature = null);
                },
              ),
              _SettingRow(
                icon: Icons.translate_rounded,
                title: S.current.language,
                value: getLocaleNameByCode(language),
                showChevron: true,
                onTap: _pickLanguage,
              ),
            ]),
            const SizedBox(height: 20),
            _SectionLabel(S.current.appearance),
            _Group(children: [
              _ThemeRow(
                title: S.current.theme,
                labels: <String>[_themeName(0), _themeName(1), _themeName(2)],
                selected: themeIndex,
                onSelected: (i) =>
                    ref.read(themeProvider.notifier).change(i),
              ),
              _AccentRow(
                title: S.current.primary_color,
                selected: primary,
                onSelected: (color) =>
                    ref.read(primaryColorProvider.notifier).change(color),
              ),
            ]),
            const SizedBox(height: 20),
            _SectionLabel(S.current.feedback),
            _Group(children: [
              _SettingRow(
                icon: Icons.mail_outline_rounded,
                title: S.current.feedback_question,
                showChevron: true,
                onTap: () => _open(Uri(
                  scheme: 'mailto',
                  path: 'newtab12138@gmail.com',
                  queryParameters: {'subject': 'Bug_Report', 'body': ''},
                )),
              ),
              _SettingRow(
                icon: Icons.send_outlined,
                title: 'Telegram',
                showChevron: true,
                onTap: () => _open(Uri.parse('https://t.me/chatbot_all')),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: c.textMuted,
        ),
      ),
    );
  }
}

/// Kartu permukaan membulat: bahasa visual yang sama dengan kartu chat,
/// navbar, dan panel server (surface putih/charcoal + bayangan lembut).
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    final List<Widget> items = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(Divider(
          height: 1,
          thickness: 1,
          indent: 66,
          endIndent: 16,
          color: c.textMuted.withOpacity(0.12),
        ));
      }
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [c.shadowFloat],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: Colors.transparent,
          child: Column(children: items),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  const _IconTile(this.icon);

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: c.accent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: c.accent),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  const _SettingRow({
    required this.icon,
    required this.title,
    this.value,
    this.trailing,
    this.showChevron = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              _IconTile(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    value!,
                    style: TextStyle(fontSize: 15, color: c.textMuted),
                  ),
                ),
              if (trailing != null) trailing!,
              if (showChevron)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 22, color: c.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  final String version;
  const _AppCard({required this.version});

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [c.shadowFloat],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset(
              'assets/images/logo_ministral.png',
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 56,
                height: 56,
                color: c.surfaceSoft,
                child: Icon(Icons.bubble_chart_rounded, color: c.accent),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ministral',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: c.textTitle,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  version.isEmpty
                      ? S.current.version
                      : '${S.current.version} $version',
                  style: TextStyle(fontSize: 13, color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemperatureRow extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  const _TemperatureRow({
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              const _IconTile(Icons.thermostat_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  S.current.tempture,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: c.surfaceSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  value.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: c.accent,
              inactiveTrackColor: c.textMuted.withOpacity(0.18),
              thumbColor: c.accent,
              overlayColor: c.accent.withOpacity(0.14),
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 9),
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: Slider(
              min: 0,
              max: 2,
              divisions: 20,
              value: value,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kontrol segmen bergaya pill (seperti indikator navbar) untuk tema.
class _ThemeRow extends StatelessWidget {
  final String title;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  const _ThemeRow({
    required this.title,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconTile(Icons.contrast_rounded),
              const SizedBox(width: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surfaceSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                for (int i = 0; i < labels.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(i),
                      child: AnimatedContainer(
                        duration: AppDims.animMed,
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: i == selected
                              ? c.accent.withOpacity(0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          labels[i],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: i == selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == selected ? c.accent : c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccentRow extends StatelessWidget {
  final String title;
  final Color selected;
  final ValueChanged<Color> onSelected;

  const _AccentRow({
    required this.title,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconTile(Icons.palette_outlined),
              const SizedBox(width: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final Color color in _kAccentChoices)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(color),
                  child: AnimatedContainer(
                    duration: AppDims.animMed,
                    curve: Curves.easeOutCubic,
                    width: 42,
                    height: 42,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.value == selected.value
                            ? color
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                      child: color.value == selected.value
                          ? const Icon(Icons.check_rounded,
                              size: 18, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class SettingWithTitle extends StatelessWidget {
  final String label;
  final Widget widget;

  const SettingWithTitle({super.key, required this.label, required this.widget});

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          widget,
        ],
      ),
    );
  }
}

class SettingItem extends ConsumerWidget {
  final String iconUrl;
  final String title;
  final String subTitle;
  final int count;
  final APIType apiType;

  const SettingItem({
    super.key,
    required this.iconUrl,
    required this.title,
    required this.subTitle,
    this.count = 0,
    required this.apiType,
  });

  @override
  Widget build(BuildContext context, ref) {
    final AppColors c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [c.shadowFloat],
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 15, right: 15, top: 10, bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 50,
              height: 50,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  iconUrl,
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      if (count > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            " ($count)",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: c.textMuted),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              CupertinoIcons.right_chevron,
              color: c.textMuted,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
