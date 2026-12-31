import 'dart:async';
import 'dart:math' as math;

import 'package:countdown_days/app/interaction_effects.dart';
import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_controls.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/platform_file_image.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_templates.dart';
import 'package:countdown_days/features/countdowns/presentation/media_file_checks.dart';
import 'package:countdown_days/features/countdowns/presentation/music_waveform.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const int _maximumCoverBytes = 10 * 1024 * 1024;

typedef CountdownCoverPicker = Future<CoverImageSelection?> Function();

class CoverImageSelection {
  const CoverImageSelection({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

Future<CoverImageSelection?> pickCountdownCover() async {
  const imageTypes = XTypeGroup(
    label: '图片',
    extensions: <String>['jpg', 'jpeg', 'png'],
    mimeTypes: <String>['image/jpeg', 'image/png'],
    uniformTypeIdentifiers: <String>['public.jpeg', 'public.png'],
  );
  final selected = await openFile(
    acceptedTypeGroups: const <XTypeGroup>[imageTypes],
  );
  if (selected == null) {
    return null;
  }

  final length = await selected.length();
  if (length > _maximumCoverBytes) {
    throw const FormatException('图片不能超过 10 MB');
  }
  final separator = selected.name.lastIndexOf('.');
  final extension = separator == -1
      ? ''
      : selected.name.substring(separator + 1).toLowerCase();
  if (!const <String>{'jpg', 'jpeg', 'png'}.contains(extension)) {
    throw const FormatException('请选择 JPG 或 PNG 图片');
  }
  final bytes = await selected.readAsBytes();
  if (bytes.isEmpty) {
    throw const FormatException('所选图片是空文件');
  }
  return CoverImageSelection(bytes: bytes, extension: extension);
}

typedef CountdownSoundPicker = Future<SoundFileSelection?> Function();

class SoundFileSelection {
  const SoundFileSelection({
    required this.bytes,
    required this.extension,
    required this.name,
  });

  final Uint8List bytes;
  final String extension;
  final String name;
}

sealed class _SoundPickerResult {
  const _SoundPickerResult();
}

final class _BundledSoundPickerResult extends _SoundPickerResult {
  const _BundledSoundPickerResult(this.assetPath);

  final String assetPath;
}

final class _ImportSoundPickerResult extends _SoundPickerResult {
  const _ImportSoundPickerResult();
}

final class _RemoveSoundPickerResult extends _SoundPickerResult {
  const _RemoveSoundPickerResult();
}

Future<SoundFileSelection?> pickCountdownSound() async {
  const soundTypes = XTypeGroup(
    label: '音频',
    extensions: <String>['mp3', 'wav', 'm4a', 'aac', 'ogg'],
    mimeTypes: <String>[
      'audio/mpeg',
      'audio/wav',
      'audio/mp4',
      'audio/aac',
      'audio/ogg',
    ],
    uniformTypeIdentifiers: <String>['public.audio'],
  );
  final selected = await openFile(
    acceptedTypeGroups: const <XTypeGroup>[soundTypes],
  );
  if (selected == null) {
    return null;
  }

  final length = await selected.length();
  if (length > maximumAudioBytes) {
    throw const FormatException('音频不能超过 50 MB');
  }
  final separator = selected.name.lastIndexOf('.');
  final extension = separator == -1
      ? ''
      : selected.name.substring(separator + 1).toLowerCase();
  if (!const <String>{'mp3', 'wav', 'm4a', 'aac', 'ogg'}.contains(extension)) {
    throw const FormatException('请选择 MP3、WAV、M4A、AAC 或 OGG 音频');
  }
  final bytes = await selected.readAsBytes();
  if (bytes.isEmpty) {
    throw const FormatException('所选音频是空文件');
  }
  return SoundFileSelection(
    bytes: bytes,
    extension: extension,
    name: selected.name,
  );
}

class CountdownEditorResult {
  const CountdownEditorResult({
    required this.title,
    required this.targetAt,
    required this.allDay,
    required this.repeatRule,
    required this.emoji,
    required this.colorValue,
    this.note = '',
    this.startAt,
    this.milestones = const <CountdownMilestone>[],
    required this.removeCover,
    required this.removeSound,
    this.coverBytes,
    this.coverExtension,
    this.soundBytes,
    this.soundExtension,
    this.soundName,
  });

  final String title;
  final DateTime targetAt;
  final bool allDay;
  final RepeatRule repeatRule;
  final String emoji;
  final int colorValue;
  final String note;
  final DateTime? startAt;
  final List<CountdownMilestone> milestones;
  final Uint8List? coverBytes;
  final String? coverExtension;
  final bool removeCover;
  final Uint8List? soundBytes;
  final String? soundExtension;
  final String? soundName;
  final bool removeSound;
}

class CountdownEditorScreen extends StatefulWidget {
  const CountdownEditorScreen({
    required this.initialDate,
    this.presetDate,
    this.event,
    this.coverPicker = pickCountdownCover,
    this.soundPicker = pickCountdownSound,
    this.audioPlayerFactory = createCountdownAudioPlayer,
    required this.audioSession,
    this.musicVisualizerEnabled = true,
    super.key,
  });

  final DateTime initialDate;

  /// Optional pre-selected date for a new event, used when adding from the
  /// month calendar on a specific day.
  final DateTime? presetDate;
  final CountdownEvent? event;
  final CountdownCoverPicker coverPicker;
  final CountdownSoundPicker soundPicker;
  final CountdownAudioPlayerFactory audioPlayerFactory;
  final GlobalCountdownAudioSession audioSession;
  final bool musicVisualizerEnabled;

  @override
  State<CountdownEditorScreen> createState() => _CountdownEditorScreenState();
}

class _CountdownEditorScreenState extends State<CountdownEditorScreen> {
  static const _colors = <int>[
    0xFF65558F,
    0xFF006C4C,
    0xFF0061A4,
    0xFF8C4A60,
    0xFF8B5000,
    0xFF735C00,
  ];
  static const _colorLabels = <int, String>{
    0xFF65558F: '紫色',
    0xFF006C4C: '绿色',
    0xFF0061A4: '蓝色',
    0xFF8C4A60: '粉色',
    0xFF8B5000: '橙色',
    0xFF735C00: '黄色',
  };

  final _formKey = GlobalKey<FormState>();
  final _titleShakeKey = GlobalKey<ShakeOnInvalidState>();
  late final TextEditingController _titleController;
  late final TextEditingController _emojiController;
  late final TextEditingController _noteController;
  late DateTime _date;
  DateTime? _startAt;
  late TimeOfDay _time;
  late int _second;
  late bool _allDay;
  late RepeatRule _repeatRule;
  late int _colorValue;
  final List<CountdownMilestone> _milestones = <CountdownMilestone>[];
  String? _previewFilePath;
  Uint8List? _selectedCoverBytes;
  String? _selectedCoverExtension;
  bool _removeExistingCover = false;
  bool _isPickingCover = false;
  CoverFileStatus _existingCoverStatus = CoverFileStatus.ok;
  bool _existingSoundMissing = false;
  Uint8List? _selectedSoundBytes;
  String? _selectedSoundExtension;
  String? _selectedSoundName;
  String? _selectedBundledSoundPath;
  Set<String> _availableBundledSoundPaths = const <String>{};
  bool _removeExistingSound = false;
  bool _isPickingSound = false;
  bool _isPreviewingSound = false;
  bool _isPreviewActionInFlight = false;
  bool _isDisposing = false;
  bool _isPickerOpen = false;
  bool _hasSubmitted = false;

  bool get _isEditing => widget.event != null;
  static const _previewSourceId = 'editor-preview';

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    final initialDate = widget.initialDate;
    final presetDate = widget.presetDate;
    final defaultTarget = presetDate == null
        ? DateTime(initialDate.year, initialDate.month, initialDate.day + 30)
        : DateTime(presetDate.year, presetDate.month, presetDate.day);
    final target = event?.targetAt ?? defaultTarget;
    _startAt = event?.startAt == null
        ? null
        : DateUtils.dateOnly(event!.startAt!);
    _titleController = TextEditingController(text: event?.title ?? '');
    _emojiController = TextEditingController(text: event?.emoji ?? '📅');
    _noteController = TextEditingController(text: event?.note ?? '');
    _date = DateUtils.dateOnly(target);
    _time = event == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay.fromDateTime(target);
    _second = event?.targetAt.second ?? 0;
    // New events default to a precise target so the hour, minute, and second
    // controls are immediately visible. Existing events retain their mode.
    _allDay = event?.allDay ?? false;
    _repeatRule = event?.repeatRule ?? RepeatRule.none;
    _colorValue = event?.colorValue ?? _colors.first;
    _milestones.addAll(event?.milestones ?? const <CountdownMilestone>[]);
    _isPreviewingSound = widget.audioSession.isPlayingFor(_previewSourceId);
    widget.audioSession.addListener(_onAudioSessionChanged);
    final coverPath = event?.coverImagePath;
    final soundPath = event?.soundPath;
    _existingCoverStatus = coverPath == null
        ? CoverFileStatus.ok
        : checkCoverFileStatusCached(coverPath);
    _existingSoundMissing =
        soundPath != null && !isReadableMediaFile(soundPath);
    unawaited(_refreshBundledSoundAvailability());
  }

  Future<void> _refreshBundledSoundAvailability() async {
    final paths = await resolveAvailableBundledSoundPaths();
    if (mounted) {
      setState(() => _availableBundledSoundPaths = paths);
    }
  }

  @override
  void dispose() {
    _isDisposing = true;
    widget.audioSession.removeListener(_onAudioSessionChanged);
    _titleController.dispose();
    _emojiController.dispose();
    _noteController.dispose();
    if (widget.audioSession.isPlayingFor(_previewSourceId)) {
      unawaited(widget.audioSession.stop());
    }
    unawaited(_deletePreviewFile());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sessionPlaying = widget.audioSession.isPlaying;
    final waveform = widget.musicVisualizerEnabled && sessionPlaying
        ? Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: LiquidGlassSurface(
              key: const ValueKey('global-music-waveform'),
              borderRadius: BorderRadius.circular(22),
              enableLensShader: false,
              elevation: 0.8,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.equalizer_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: MusicWaveform(
                        key: const ValueKey('global-music-waveform-bars'),
                        seed: (widget.audioSession.currentPath ?? '').hashCode,
                        color: theme.colorScheme.primary,
                        isPlaying: sessionPlaying,
                        progress: widget.audioSession.progress,
                        progressListenable:
                            widget.audioSession.progressListenable,
                        height: 28,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          )
        : null;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? Padding(
                padding: const EdgeInsets.all(6),
                child: JellyButton(
                  child: LiquidGlassCapsule(child: const BackButton()),
                ),
              )
            : null,
        title: Text(_isEditing ? '编辑倒数日' : '新建倒数日'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: JellyButton(
              child: LiquidGlassCapsule(
                tintColor: theme.colorScheme.primary,
                child: MagneticPointer(
                  maxTranslation: 2.5,
                  maxPressTranslation: 2,
                  child: TapBurst(
                    color: theme.colorScheme.primary,
                    child: TextButton(
                      key: const ValueKey('save-countdown'),
                      onPressed: _save,
                      child: const Text('保存'),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (!_isEditing) ...[
                _SectionLabel(label: '快速模板'),
                const SizedBox(height: 4),
                Text(
                  '点一下就能填入常用设置，保存前仍可自由修改。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: countdownTemplates
                      .map(
                        (template) => MagneticPointer(
                          maxTranslation: 3,
                          maxPressTranslation: 2,
                          child: TapBurst(
                            color: Color(template.colorValue),
                            child: JellyButton(
                              child: LiquidGlassCapsule(
                                radius: 20,
                                elevation: 0.12,
                                child: InkWell(
                                  key: ValueKey('template-${template.id}'),
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _applyTemplate(template),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          template.emoji,
                                          style: const TextStyle(fontSize: 15),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          template.label,
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: 16),
              ],
              ShakeOnInvalid(
                key: _titleShakeKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 84,
                      child: LiquidGlassCapsule(
                        radius: 22,
                        child: TextFormField(
                          controller: _emojiController,
                          decoration: const InputDecoration(
                            labelText: '图标',
                            counterText: '',
                          ),
                          maxLength: 2,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LiquidGlassCapsule(
                        radius: 22,
                        child: TextFormField(
                          key: const ValueKey('countdown-title'),
                          autofocus: !_isEditing,
                          controller: _titleController,
                          decoration: const InputDecoration(
                            hintText: '例如：生日、旅行、考试',
                            labelText: '名称',
                          ),
                          maxLength: 40,
                          textInputAction: TextInputAction.done,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? '请输入倒数日名称'
                              : null,
                          onFieldSubmitted: (_) => _save(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LiquidGlassCapsule(
                radius: 22,
                child: TextFormField(
                  key: const ValueKey('countdown-note'),
                  controller: _noteController,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.edit_note_rounded),
                    labelText: '备注（可选）',
                    hintText: '记下礼物清单、地点或想说的话',
                  ),
                  maxLength: 240,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                ),
              ),
              const SizedBox(height: 12),
              _SectionLabel(label: '时间'),
              const SizedBox(height: 8),
              _GlassAction(
                child: ListTile(
                  key: const ValueKey('pick-date'),
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('目标日期'),
                  subtitle: const Text('可配合下方时间精确到秒'),
                  trailing: Text(_formatDate(_date)),
                  onTap: _pickDate,
                ),
              ),
              const SizedBox(height: 10),
              _GlassAction(
                child: ListTile(
                  key: const ValueKey('pick-start-date'),
                  enabled: _repeatRule == RepeatRule.none,
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('起始日期（可选）'),
                  subtitle: Text(
                    _repeatRule == RepeatRule.none
                        ? '设置后在单次倒数卡片上显示时间进度'
                        : '重复倒数日暂不显示时间进度',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_startAt == null ? '未设置' : _formatDate(_startAt!)),
                      if (_startAt != null) ...[
                        const SizedBox(width: 2),
                        IconButton(
                          key: const ValueKey('clear-start-date'),
                          tooltip: '清除起始日期',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          iconSize: 18,
                          onPressed: () => setState(() => _startAt = null),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ],
                  ),
                  onTap: _repeatRule == RepeatRule.none ? _pickStartDate : null,
                ),
              ),
              const SizedBox(height: 10),
              _GlassAction(
                child: LiquidGlassSwitchTile(
                  key: const ValueKey('all-day-switch'),
                  secondary: const Icon(Icons.schedule_outlined),
                  title: const Text('全天事件'),
                  subtitle: const Text('开启后按整天计算；关闭后可设置时、分、秒'),
                  value: _allDay,
                  onChanged: (value) => setState(() => _allDay = value),
                ),
              ),
              if (!_allDay) ...[
                const SizedBox(height: 10),
                _GlassAction(
                  child: ListTile(
                    key: const ValueKey('pick-time'),
                    leading: const Icon(Icons.access_time),
                    title: const Text('具体时间（滑动滚轮）'),
                    subtitle: const Text('像手机时间选择器一样上下滑动时、分、秒'),
                    trailing: Text(_formatClock(_time, _second)),
                    onTap: _pickTime,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              _SectionLabel(label: '重复'),
              const SizedBox(height: 8),
              _GlassAction(
                child: DropdownButtonFormField<RepeatRule>(
                  initialValue: _repeatRule,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.repeat),
                    labelText: '重复周期',
                  ),
                  items: RepeatRule.values
                      .map(
                        (rule) => DropdownMenuItem<RepeatRule>(
                          value: rule,
                          child: Text(repeatRuleLabel(rule)),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _repeatRule = value);
                    }
                  },
                ),
              ),
              const SizedBox(height: 20),
              _SectionLabel(label: '里程碑（可选）'),
              const SizedBox(height: 8),
              _MilestonesEditor(
                milestones: _sortedMilestones,
                enabled: _repeatRule == RepeatRule.none,
                onAdd: _addMilestone,
                onRemove: _removeMilestone,
              ),
              const SizedBox(height: 20),
              _SectionLabel(label: '自定义封面'),
              const SizedBox(height: 8),
              _CoverEditor(
                existingPath: widget.event?.coverImagePath,
                existingStatus: _existingCoverStatus,
                selectedBytes: _selectedCoverBytes,
                removeExisting: _removeExistingCover,
                isPicking: _isPickingCover,
                onPick: _pickCover,
                onRemove: _removeCover,
              ),
              const SizedBox(height: 20),
              _SectionLabel(label: '到期声音'),
              const SizedBox(height: 8),
              _SoundEditor(
                existingPath: widget.event?.soundPath,
                existingName: widget.event?.soundName,
                existingMissing:
                    _existingSoundMissing && _selectedSoundBytes == null,
                selectedName: _selectedSoundName,
                selectedBundledAssetPath: _selectedBundledSoundPath,
                hasSelectedBytes: _selectedSoundBytes != null,
                removeExisting: _removeExistingSound,
                isPicking: _isPickingSound,
                isPreviewing: _isPreviewingSound,
                isPreviewActionInFlight: _isPreviewActionInFlight,
                onChoose: _showSoundPicker,
                onPreview: _toggleSoundPreview,
                onRemove: _removeSound,
              ),
              const SizedBox(height: 20),
              _SectionLabel(label: '卡片颜色'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _colors
                    .map((colorValue) {
                      final selected = _colorValue == colorValue;
                      final colorLabel = _colorLabels[colorValue]!;
                      return Semantics(
                        button: true,
                        label: selected ? '已选择$colorLabel' : '选择$colorLabel',
                        selected: selected,
                        child: JellyButton(
                          child: LiquidGlassCapsule(
                            radius: 28,
                            tintColor: Color(colorValue),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(28),
                              onTap: () =>
                                  setState(() => _colorValue = colorValue),
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 170),
                                curve: Curves.easeOutBack,
                                scale: selected ? 1.08 : 1,
                                child: SizedBox.square(
                                  dimension: 48,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Color(colorValue)
                                          .withValues(alpha: 0.92),
                                      shape: BoxShape.circle,
                                    ),
                                    child: selected
                                        ? const Icon(
                                            Icons.check_rounded,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: 24),
              Text(
                '非重复事件到期后会自动显示“已经过去”；重复事件会切换到下一次日期。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: waveform,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Future<void> _pickDate() async {
    if (_isPickerOpen) {
      return;
    }
    _isPickerOpen = true;
    try {
      // Imported events may legitimately use any year in 0001-9999. Keep the
      // default range for normal edits, but widen it when the existing target
      // falls outside so showDatePicker's initialDate bounds assertion (and a
      // broken picker) cannot trigger on an imported event.
      final defaultFirst = DateTime(1900);
      final defaultLast = DateTime(2200, 12, 31);
      final selected = await showDatePicker(
        context: context,
        firstDate: _date.isBefore(defaultFirst) ? _date : defaultFirst,
        initialDate: _date,
        lastDate: _date.isAfter(defaultLast) ? _date : defaultLast,
        builder: _glassPickerBuilder,
      );
      if (selected != null && mounted) {
        setState(() => _date = selected);
      }
    } finally {
      _isPickerOpen = false;
    }
  }

  Future<void> _pickStartDate() async {
    if (_isPickerOpen) {
      return;
    }
    _isPickerOpen = true;
    try {
      final defaultFirst = DateTime(1900);
      final targetDay = DateUtils.dateOnly(_date);
      // Widen down to year 1 for imported far-past targets; otherwise the
      // default 1900 lower bound can exceed lastDate and invert the picker
      // range. Use calendar arithmetic instead of subtract(Duration) so DST
      // transitions cannot skip a day.
      final firstDate = targetDay.isBefore(defaultFirst)
          ? DateTime(1)
          : defaultFirst;
      final dayBeforeTarget = DateTime(
        targetDay.year,
        targetDay.month,
        targetDay.day - 1,
      );
      final lastDate = dayBeforeTarget.isBefore(firstDate)
          ? firstDate
          : dayBeforeTarget;
      final existing = _startAt;
      final initialDate =
          existing != null &&
              !existing.isBefore(firstDate) &&
              !existing.isAfter(lastDate)
          ? existing
          : lastDate;
      final selected = await showDatePicker(
        context: context,
        firstDate: firstDate,
        initialDate: initialDate,
        lastDate: lastDate,
        builder: _glassPickerBuilder,
      );
      if (selected != null && mounted) {
        setState(() => _startAt = DateUtils.dateOnly(selected));
      }
    } finally {
      _isPickerOpen = false;
    }
  }

  Future<void> _pickTime() async {
    if (_isPickerOpen) {
      return;
    }
    _isPickerOpen = true;
    try {
      final selected = await showDialog<({TimeOfDay time, int second})>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: LiquidGlassSurface(
              key: const ValueKey('wheel-time-picker-glass'),
              borderRadius: BorderRadius.circular(30),
              enableLensShader: true,
              enableSharedLens: true,
              isolateBackdropGroup: true,
              interactive: false,
              elevation: 1.1,
              child: Material(
                color: Colors.transparent,
                child: _WheelTimePicker(
                  key: const ValueKey('wheel-time-picker'),
                  initialTime: _time,
                  initialSecond: _second,
                ),
              ),
            ),
          ),
        ),
      );
      if (selected != null && mounted) {
        setState(() {
          _time = selected.time;
          _second = selected.second;
        });
      }
    } finally {
      _isPickerOpen = false;
    }
  }

  Widget _glassPickerBuilder(BuildContext context, Widget? child) {
    final theme = Theme.of(context);
    final transparent = theme.copyWith(
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      datePickerTheme: theme.datePickerTheme.copyWith(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      timePickerTheme: theme.timePickerTheme.copyWith(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
    );
    return Theme(data: transparent, child: child ?? const SizedBox.shrink());
  }

  Future<void> _pickCover() async {
    if (_isPickingCover || _isDisposing) {
      return;
    }
    setState(() => _isPickingCover = true);
    try {
      final selected = await widget.coverPicker();
      if (selected != null && mounted) {
        setState(() {
          _selectedCoverBytes = selected.bytes;
          _selectedCoverExtension = selected.extension;
          _removeExistingCover = false;
          _existingCoverStatus = CoverFileStatus.ok;
        });
      }
    } on FormatException catch (error) {
      if (mounted) {
        _showCoverError(error.message.toString());
      }
    } on Object {
      if (mounted) {
        _showCoverError('无法读取这张图片，请换一张重试');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingCover = false);
      }
    }
  }

  void _removeCover() {
    setState(() {
      _selectedCoverBytes = null;
      _selectedCoverExtension = null;
      _removeExistingCover = widget.event?.coverImagePath != null;
      _existingCoverStatus = CoverFileStatus.ok;
    });
  }

  void _showCoverError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickSound() async {
    if (_isPickingSound || _isDisposing) {
      return;
    }
    setState(() => _isPickingSound = true);
    try {
      final selected = await widget.soundPicker();
      if (selected != null && mounted) {
        await _stopPreview();
        if (!mounted) {
          return;
        }
        setState(() {
          _selectedSoundBytes = selected.bytes;
          _selectedSoundExtension = selected.extension;
          _selectedSoundName = selected.name;
          _selectedBundledSoundPath = null;
          _removeExistingSound = false;
          _existingSoundMissing = false;
          _isPreviewingSound = false;
        });
      }
    } on FormatException catch (error) {
      if (mounted) {
        _showSoundError(error.message.toString());
      }
    } on Object {
      if (mounted) {
        _showSoundError('无法读取这段音频，请换一个文件重试');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingSound = false);
      }
    }
  }

  Future<void> _showSoundPicker() async {
    if (_isPickingSound || _isPickerOpen || _isDisposing) {
      return;
    }
    _isPickerOpen = true;
    try {
      await _showSoundPickerSheet();
    } finally {
      _isPickerOpen = false;
    }
  }

  Future<void> _showSoundPickerSheet() async {
    final existingPath = widget.event?.soundPath;
    final hasSound =
        _selectedSoundBytes != null ||
        (existingPath != null && !_removeExistingSound);
    final currentName =
        _selectedSoundName ??
        widget.event?.soundName ??
        (hasSound ? '自定义声音' : '未设置声音');

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final selection = await showModalBottomSheet<_SoundPickerResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: true,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final screenSize = MediaQuery.sizeOf(sheetContext);
        final viewInsets = MediaQuery.viewInsetsOf(sheetContext);
        final width = math.min(760.0, math.max(280.0, screenSize.width - 24));
        final availableHeight = math.max(
          0.0,
          screenSize.height - viewInsets.bottom - 32,
        );
        final height = math.min(720.0, availableHeight);
        return Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + viewInsets.bottom),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: width,
              height: height,
              child: LiquidGlassSurface(
                key: const ValueKey('sound-picker-glass-surface'),
                borderRadius: BorderRadius.circular(30),
                enableLensShader: true,
                enableSharedLens: true,
                isolateBackdropGroup: true,
                interactive: false,
                elevation: 1.15,
                child: Material(
                  color: Colors.transparent,
                  child: _SoundSelectionSheet(
                    key: const ValueKey('sound-picker-sheet'),
                    currentName: currentName,
                    hasSound: hasSound,
                    selectedAssetPath: _selectedBundledSoundPath,
                    availableAssetPaths: _availableBundledSoundPaths,
                    audioSession: widget.audioSession,
                    previewSourceId: _previewSourceId,
                    onPreview: _toggleSoundPreview,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted || selection == null) {
      return;
    }
    switch (selection) {
      case _BundledSoundPickerResult(:final assetPath):
        await _loadBuiltinSound(assetPath);
      case _ImportSoundPickerResult():
        await _pickSound();
      case _RemoveSoundPickerResult():
        _removeSound();
    }
  }

  Future<void> _loadBuiltinSound(String assetPath) async {
    if (!_availableBundledSoundPaths.contains(assetPath)) {
      _showSoundError('当前构建未包含该内置音频，请改用本地导入');
      return;
    }
    final option = bundledSoundOptions.firstWhere(
      (candidate) => candidate.assetPath == assetPath,
    );
    setState(() => _isPickingSound = true);
    try {
      final data = await rootBundle.load(option.assetPath);
      await _stopPreview();
      if (!mounted) {
        return;
      }
      setState(() {
        // Keep the AssetBundle view directly. Copying it here used to double
        // peak memory before the preview and persistence stages.
        _selectedSoundBytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        _selectedSoundExtension = option.extension;
        _selectedSoundName = option.label;
        _selectedBundledSoundPath = option.assetPath;
        _removeExistingSound = false;
        _existingSoundMissing = false;
        _isPreviewingSound = false;
      });
    } on Object {
      if (mounted) {
        _showSoundError('内置音频加载失败，请改用本地导入');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingSound = false);
      }
    }
  }

  Future<void> _toggleSoundPreview() async {
    if (_isDisposing || _isPreviewActionInFlight) {
      return;
    }
    _isPreviewActionInFlight = true;
    if (mounted) {
      setState(() {});
    }
    try {
      if (_isPreviewingSound) {
        await _stopPreview();
        if (mounted) {
          setState(() => _isPreviewingSound = false);
        }
        return;
      }
      final path = await _previewPath();
      if (path == null || _isDisposing) {
        return;
      }
      await widget.audioSession.toggle(
        sourceId: _previewSourceId,
        path: path,
        volume: 0.8,
      );
      if (mounted) {
        setState(
          () => _isPreviewingSound = widget.audioSession.isPlayingFor(
            _previewSourceId,
          ),
        );
      }
    } on Object catch (error) {
      debugPrint('Countdown audio preview failed: $error');
      await _stopPreview();
      if (mounted) {
        _showSoundError(
          error is AudioPlaybackException
              ? error.userMessage
              : '试听失败，请检查音频格式后重试',
        );
      }
    } finally {
      _isPreviewActionInFlight = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _removeSound() {
    unawaited(_stopPreview());
    setState(() {
      _selectedSoundBytes = null;
      _selectedSoundExtension = null;
      _selectedSoundName = null;
      _selectedBundledSoundPath = null;
      _removeExistingSound = widget.event?.soundPath != null;
      _existingSoundMissing = false;
      _isPreviewingSound = false;
    });
  }

  Future<void> _stopPreview() async {
    if (widget.audioSession.isPlayingFor(_previewSourceId)) {
      await widget.audioSession.stop();
    }
    if (mounted && !_isDisposing) {
      setState(() => _isPreviewingSound = false);
    }
    await _deletePreviewFile();
  }

  Future<String?> _previewPath() async {
    final selectedBytes = _selectedSoundBytes;
    if (selectedBytes != null) {
      final extension = _selectedSoundExtension ?? 'ogg';
      final file = await _writePreviewFile(selectedBytes, extension);
      return file.path;
    }

    final existingPath = widget.event?.soundPath;
    if (existingPath == null || _removeExistingSound) {
      return null;
    }
    return existingPath;
  }

  Future<File> _writePreviewFile(Uint8List bytes, String extension) async {
    await _deletePreviewFile();
    final directory = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}preview',
    );
    await directory.create(recursive: true);
    final file = File(
      '${directory.path}${Platform.pathSeparator}preview_'
      '${DateTime.now().microsecondsSinceEpoch}.$extension',
    );
    await file.writeAsBytes(bytes, flush: true);
    _previewFilePath = file.path;
    return file;
  }

  Future<void> _deletePreviewFile() async {
    final path = _previewFilePath;
    if (path == null) {
      return;
    }
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
      if (_previewFilePath == path) {
        _previewFilePath = null;
      }
    } on Object {
      // Keep the path so a later stop/dispose can retry after Windows releases
      // the decoder's file handle.
    }
  }

  void _onAudioSessionChanged() {
    if (!mounted) {
      return;
    }
    setState(
      () => _isPreviewingSound = widget.audioSession.isPlayingFor(
        _previewSourceId,
      ),
    );
  }

  void _showSoundError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<CountdownMilestone> get _sortedMilestones {
    final sorted = List<CountdownMilestone>.of(_milestones);
    sorted.sort((left, right) {
      final leftDay = DateUtils.dateOnly(left.targetAt);
      final rightDay = DateUtils.dateOnly(right.targetAt);
      final byDate = leftDay.compareTo(rightDay);
      return byDate != 0 ? byDate : left.label.compareTo(right.label);
    });
    return sorted;
  }

  void _applyTemplate(CountdownTemplate template) {
    final now = widget.initialDate;
    final target = template.resolveTarget(now);
    setState(() {
      _titleController.text = template.title;
      _emojiController.text = template.emoji;
      _noteController.text = template.note;
      _date = DateUtils.dateOnly(target);
      _time = TimeOfDay(hour: target.hour, minute: target.minute);
      _second = 0;
      _allDay = template.allDay;
      _repeatRule = template.repeatRule;
      _colorValue = template.colorValue;
      _startAt = template.resolveStartAt(now);
      _milestones
        ..clear()
        ..addAll(template.resolveMilestones(now));
    });
  }

  Future<void> _addMilestone() async {
    if (_isPickerOpen || _isDisposing) {
      return;
    }
    _isPickerOpen = true;
    try {
      await _showAddMilestoneDialog();
    } finally {
      _isPickerOpen = false;
    }
  }

  Future<void> _showAddMilestoneDialog() async {
    final today = DateUtils.dateOnly(widget.initialDate);
    final targetDay = DateUtils.dateOnly(_date);
    final firstDate = targetDay.isBefore(today) ? targetDay : today;
    var initialDate = DateTime(
      targetDay.year,
      targetDay.month,
      targetDay.day - 7,
    );
    if (initialDate.isBefore(firstDate)) {
      initialDate = firstDate;
    }
    if (initialDate.isAfter(targetDay)) {
      initialDate = targetDay;
    }
    final draft = await showDialog<_MilestoneDraft>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (context) => _AddMilestoneDialog(
        initialDate: initialDate,
        firstDate: firstDate,
        lastDate: targetDay,
      ),
    );
    if (draft == null || !mounted) {
      return;
    }
    setState(() {
      _milestones.add(
        CountdownMilestone(
          label: draft.label,
          targetAt: DateUtils.dateOnly(draft.targetAt),
        ),
      );
    });
  }

  void _removeMilestone(int sortedIndex) {
    final sorted = _sortedMilestones;
    if (sortedIndex < 0 || sortedIndex >= sorted.length) {
      return;
    }
    final milestone = sorted[sortedIndex];
    setState(() => _milestones.remove(milestone));
  }

  void _save() {
    if (_hasSubmitted || _isDisposing) {
      return;
    }
    if (!_formKey.currentState!.validate()) {
      _titleShakeKey.currentState?.shake();
      return;
    }
    _hasSubmitted = true;
    final targetAt = _allDay
        ? DateTime(_date.year, _date.month, _date.day)
        : DateTime(
            _date.year,
            _date.month,
            _date.day,
            _time.hour,
            _time.minute,
            _second,
          );
    final cleanMilestones = _repeatRule == RepeatRule.none
        ? List<CountdownMilestone>.unmodifiable(_sortedMilestones)
        : const <CountdownMilestone>[];
    Navigator.of(context).pop(
      CountdownEditorResult(
        title: _titleController.text.trim(),
        targetAt: targetAt,
        allDay: _allDay,
        repeatRule: _repeatRule,
        emoji: _emojiController.text.trim().isEmpty
            ? '📅'
            : _emojiController.text.trim(),
        colorValue: _colorValue,
        note: _noteController.text.trim(),
        startAt: _startAt == null
            ? null
            : DateTime(_startAt!.year, _startAt!.month, _startAt!.day),
        milestones: cleanMilestones,
        coverBytes: _selectedCoverBytes,
        coverExtension: _selectedCoverExtension,
        removeCover: _removeExistingCover,
        soundBytes: _selectedSoundBytes,
        soundExtension: _selectedSoundExtension,
        soundName: _selectedSoundName,
        removeSound: _removeExistingSound,
      ),
    );
  }
}

String _formatClock(TimeOfDay time, int second) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  final secondPart = second.toString().padLeft(2, '0');
  return '$hour:$minute:$secondPart';
}

/// A native-style scrolling wheel for selecting an hour, minute, and second.
///
/// The selector deliberately uses [CupertinoPicker] rather than a clock face
/// or numeric keypad so it feels like the time pickers on a phone.
class _WheelTimePicker extends StatefulWidget {
  const _WheelTimePicker({
    required this.initialTime,
    required this.initialSecond,
    super.key,
  });

  final TimeOfDay initialTime;
  final int initialSecond;

  @override
  State<_WheelTimePicker> createState() => _WheelTimePickerState();
}

class _WheelTimePickerState extends State<_WheelTimePicker> {
  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;
  late final FixedExtentScrollController _secondController;
  late int _hour;
  late int _minute;
  late int _second;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
    _second = widget.initialSecond;
    _hourController = FixedExtentScrollController(initialItem: _hour);
    _minuteController = FixedExtentScrollController(initialItem: _minute);
    _secondController = FixedExtentScrollController(initialItem: _second);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    _secondController.dispose();
    super.dispose();
  }

  Widget _buildWheel({
    required String label,
    required String pickerKey,
    required FixedExtentScrollController controller,
    required int itemCount,
    required int selectedValue,
    required ValueChanged<int> onSelectedItemChanged,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 7),
          SizedBox(
            height: 176,
            child: LiquidGlassSurface(
              borderRadius: BorderRadius.circular(22),
              enableBlur: false,
              enableLensShader: false,
              enableSharedLens: false,
              interactive: false,
              elevation: 0.2,
              child: CupertinoPicker(
                key: ValueKey(pickerKey),
                scrollController: controller,
                itemExtent: 44,
                useMagnifier: true,
                magnification: 1.12,
                selectionOverlay: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.08),
                    border: Border.symmetric(
                      horizontal: BorderSide(
                        color: Colors.white.withValues(alpha: 0.17),
                        width: 0.7,
                      ),
                    ),
                  ),
                ),
                onSelectedItemChanged: onSelectedItemChanged,
                children: List<Widget>.generate(itemCount, (index) {
                  final isSelected = index == selectedValue;
                  return Center(
                    child: Text(
                      index.toString().padLeft(2, '0'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '滑动选择目标时间',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '上下滑动小时、分钟和秒钟，目标时刻可精确到秒。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _buildWheel(
                label: '小时',
                pickerKey: 'wheel-time-hour',
                controller: _hourController,
                itemCount: 24,
                selectedValue: _hour,
                onSelectedItemChanged: (value) => setState(() => _hour = value),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 5, 68),
                child: Text(
                  ':',
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _buildWheel(
                label: '分钟',
                pickerKey: 'wheel-time-minute',
                controller: _minuteController,
                itemCount: 60,
                selectedValue: _minute,
                onSelectedItemChanged: (value) =>
                    setState(() => _minute = value),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 5, 68),
                child: Text(
                  ':',
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _buildWheel(
                label: '秒',
                pickerKey: 'wheel-time-second',
                controller: _secondController,
                itemCount: 60,
                selectedValue: _second,
                onSelectedItemChanged: (value) =>
                    setState(() => _second = value),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              JellyButton(
                child: LiquidGlassCapsule(
                  child: TextButton(
                    key: const ValueKey('wheel-time-cancel'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('取消'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              JellyButton(
                child: LiquidGlassCapsule(
                  tintColor: theme.colorScheme.primary,
                  child: FilledButton(
                    key: const ValueKey('wheel-time-confirm'),
                    onPressed: () => Navigator.of(context).pop((
                      time: TimeOfDay(hour: _hour, minute: _minute),
                      second: _second,
                    )),
                    child: const Text('确定'),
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

class _CoverEditor extends StatelessWidget {
  const _CoverEditor({
    required this.existingPath,
    required this.existingStatus,
    required this.selectedBytes,
    required this.removeExisting,
    required this.isPicking,
    required this.onPick,
    required this.onRemove,
  });

  final String? existingPath;
  final CoverFileStatus existingStatus;
  final Uint8List? selectedBytes;
  final bool removeExisting;
  final bool isPicking;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  bool get _hasCover =>
      selectedBytes != null || (existingPath != null && !removeExisting);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasExistingCover = existingPath != null && !removeExisting;
    final showMissingPlaceholder =
        selectedBytes == null &&
        hasExistingCover &&
        existingStatus != CoverFileStatus.ok;
    final ImageProvider<Object>? originalProvider = selectedBytes != null
        ? MemoryImage(selectedBytes!)
        : hasExistingCover && !showMissingPlaceholder
        ? platformFileImage(existingPath!)
        : null;
    final provider = originalProvider == null
        ? null
        : memorySafeImageProvider(
            originalProvider,
            maxWidth: memorySafeCoverWidth,
            maxHeight: memorySafeCoverHeight,
          );
    final missingHint = existingStatus == CoverFileStatus.unreadable
        ? '封面文件已损坏或无法读取，请重新选择封面或移除。'
        : '封面文件已丢失，请重新选择封面或移除。';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 7,
          child: _CoverPreview(
            provider: provider,
            existingStatus: showMissingPlaceholder
                ? existingStatus
                : CoverFileStatus.ok,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            JellyButton(
              child: LiquidGlassCapsule(
                child: FilledButton.tonalIcon(
                  key: const ValueKey('pick-cover'),
                  onPressed: isPicking ? null : onPick,
                  icon: isPicking
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    showMissingPlaceholder
                        ? '重新选择封面'
                        : _hasCover
                        ? '更换封面'
                        : '选择封面',
                  ),
                ),
              ),
            ),
            if (_hasCover)
              JellyButton(
                child: LiquidGlassCapsule(
                  child: TextButton.icon(
                    key: const ValueKey('remove-cover'),
                    onPressed: isPicking ? null : onRemove,
                    icon: const Icon(Icons.hide_image_outlined),
                    label: const Text('移除'),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          showMissingPlaceholder ? missingHint : 'JPG / PNG，最大 10 MB',
          key: const ValueKey('cover-editor-hint'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: showMissingPlaceholder
                ? theme.colorScheme.error
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _CoverPreview extends StatelessWidget {
  const _CoverPreview({required this.provider, required this.existingStatus});

  final ImageProvider<Object>? provider;
  final CoverFileStatus existingStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glassOpacity = LiquidGlassScope.opacityOf(context);
    final hasBrokenExistingFile = existingStatus != CoverFileStatus.ok;
    final brokenLabel = existingStatus == CoverFileStatus.unreadable
        ? '封面文件已损坏或无法读取，请重新选择'
        : '封面文件已丢失，请重新选择';
    final image = hasBrokenExistingFile
        ? _CoverPlaceholder(
            color: theme.colorScheme.errorContainer,
            label: brokenLabel,
            icon: Icons.broken_image_outlined,
          )
        : provider == null
        ? Image(
            image: memorySafeImageProvider(
              const AssetImage('assets/images/default_background.png'),
              maxWidth: memorySafeCoverWidth,
              maxHeight: memorySafeCoverHeight,
            ),
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          )
        : Image(
            image: provider!,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _CoverPlaceholder(
              color: theme.colorScheme.errorContainer,
              label: '封面无法读取，请重新选择',
              icon: Icons.broken_image_outlined,
            ),
          );
    return LiquidGlassSurface(
      borderRadius: BorderRadius.circular(26),
      elevation: 0.75,
      enableBlur: false,
      interactive: false,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LiquidGlassImageLens(
              key: const ValueKey('cover-editor-glass-blur'),
              radius: 26,
              enableLensShader: true,
              child: image,
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('cover-editor-glass-overlay'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        theme.colorScheme.surface.withValues(
                          alpha: 0.012 + (0.10 * glassOpacity),
                        ),
                        theme.colorScheme.primary.withValues(
                          alpha: 0.006 + (0.035 * glassOpacity),
                        ),
                        Colors.transparent,
                      ],
                      stops: const [0, 0.44, 1],
                    ),
                  ),
                ),
              ),
            ),
            if (provider == null && !hasBrokenExistingFile)
              Center(
                child: LiquidGlassCapsule(
                  elevation: 0.25,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      '默认照片背景 · 可自定义封面',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        shadows: const [
                          Shadow(color: Colors.black45, blurRadius: 8),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder({
    required this.color,
    this.label = '暂未设置封面',
    this.icon = Icons.image_outlined,
  });

  final Color color;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.22),
            theme.colorScheme.surface.withValues(alpha: 0.04),
          ],
        ),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SoundEditor extends StatelessWidget {
  const _SoundEditor({
    required this.existingPath,
    required this.existingName,
    required this.existingMissing,
    required this.selectedName,
    required this.selectedBundledAssetPath,
    required this.hasSelectedBytes,
    required this.removeExisting,
    required this.isPicking,
    required this.isPreviewing,
    required this.isPreviewActionInFlight,
    required this.onChoose,
    required this.onPreview,
    required this.onRemove,
  });

  final String? existingPath;
  final String? existingName;
  final bool existingMissing;
  final String? selectedName;
  final String? selectedBundledAssetPath;
  final bool hasSelectedBytes;
  final bool removeExisting;
  final bool isPicking;
  final bool isPreviewing;
  final bool isPreviewActionInFlight;
  final VoidCallback onChoose;
  final VoidCallback onPreview;
  final VoidCallback onRemove;

  bool get _hasSound =>
      hasSelectedBytes || (existingPath != null && !removeExisting);

  bool get _showMissing => existingMissing && !hasSelectedBytes;

  String get _displayName =>
      selectedName ??
      existingName ??
      (existingPath == null ? '未设置声音' : '自定义声音');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: LiquidGlassSurface(
                borderRadius: BorderRadius.circular(22),
                elevation: 0.45,
                interactive: false,
                child: ListTile(
                  leading: Icon(
                    _showMissing
                        ? Icons.music_off_outlined
                        : _hasSound
                        ? Icons.music_note
                        : Icons.music_off_outlined,
                    color: _showMissing ? theme.colorScheme.error : null,
                  ),
                  title: Text(
                    _displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _showMissing ? '声音文件已丢失，请重新导入音频' : '保存后可从倒数卡片播放',
                    key: const ValueKey('sound-editor-status'),
                    style: _showMissing
                        ? TextStyle(color: theme.colorScheme.error)
                        : null,
                  ),
                ),
              ),
            ),
            if (_hasSound) ...[
              const SizedBox(width: 8),
              JellyButton(
                child: LiquidGlassCapsule(
                  radius: 28,
                  tintColor: isPreviewing ? theme.colorScheme.primary : null,
                  child: IconButton(
                    key: const ValueKey('preview-sound'),
                    tooltip: isPreviewing ? '停止试听' : '试听声音',
                    onPressed: isPicking || isPreviewActionInFlight
                        ? null
                        : onPreview,
                    icon: Icon(
                      isPreviewing ? Icons.stop_circle : Icons.play_circle,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            KeyedSubtree(
              key: const ValueKey('builtin-sound'),
              child: JellyButton(
                child: LiquidGlassCapsule(
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('pick-sound'),
                    onPressed: isPicking ? null : onChoose,
                    icon: isPicking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.library_music_outlined),
                    label: Text(
                      _showMissing
                          ? '重新导入声音'
                          : _hasSound
                          ? '更换声音'
                          : '选择声音',
                    ),
                  ),
                ),
              ),
            ),
            if (_hasSound)
              JellyButton(
                child: LiquidGlassCapsule(
                  child: TextButton.icon(
                    key: const ValueKey('remove-sound'),
                    onPressed: isPicking ? null : onRemove,
                    icon: const Icon(Icons.music_off_outlined),
                    label: const Text('移除'),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          '在液态玻璃音乐库中选择内置音频，或浏览本机文件。支持 MP3、WAV、M4A、AAC、OGG，最大 50 MB。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SoundSelectionSheet extends StatefulWidget {
  const _SoundSelectionSheet({
    required this.currentName,
    required this.hasSound,
    required this.selectedAssetPath,
    this.availableAssetPaths = const <String>{},
    required this.audioSession,
    required this.previewSourceId,
    required this.onPreview,
    super.key,
  });

  final String currentName;
  final bool hasSound;
  final String? selectedAssetPath;
  final Set<String> availableAssetPaths;
  final GlobalCountdownAudioSession audioSession;
  final String previewSourceId;
  final Future<void> Function() onPreview;

  @override
  State<_SoundSelectionSheet> createState() => _SoundSelectionSheetState();
}

class _SoundSelectionSheetState extends State<_SoundSelectionSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _previewActionInFlight = false;

  List<BundledSoundOption> get _availableOptions => bundledSoundOptions
      .where((option) => widget.availableAssetPaths.contains(option.assetPath))
      .toList(growable: false);

  List<BundledSoundOption> get _filteredOptions {
    final available = _availableOptions;
    final normalizedQuery = _query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return available;
    }
    return available
        .where(
          (option) =>
              option.label.toLowerCase().contains(normalizedQuery) ||
              option.assetPath.toLowerCase().contains(normalizedQuery),
        )
        .toList(growable: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _togglePreview() async {
    if (_previewActionInFlight) {
      return;
    }
    setState(() => _previewActionInFlight = true);
    try {
      await widget.onPreview();
    } finally {
      if (mounted) {
        setState(() => _previewActionInFlight = false);
      }
    }
  }

  void _closeWith(_SoundPickerResult result) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = _filteredOptions;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '选择声音',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '全部控件跟随全局液态玻璃透明度与透镜强度',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              JellyButton(
                child: LiquidGlassCapsule(
                  child: IconButton(
                    key: const ValueKey('sound-picker-close'),
                    tooltip: '关闭声音选择',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ),
            ],
          ),
          if (widget.hasSound) ...[
            const SizedBox(height: 12),
            AnimatedBuilder(
              animation: widget.audioSession,
              builder: (context, _) {
                final isPreviewing = widget.audioSession.isPlayingFor(
                  widget.previewSourceId,
                );
                return LiquidGlassSurface(
                  key: const ValueKey('sound-picker-current-glass'),
                  borderRadius: BorderRadius.circular(22),
                  enableBlur: false,
                  interactive: false,
                  elevation: 0.3,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(
                      children: [
                        Icon(
                          isPreviewing
                              ? Icons.graphic_eq_rounded
                              : Icons.music_note_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.currentName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 5),
                              MusicWaveform(
                                key: const ValueKey('sound-picker-waveform'),
                                seed: widget.currentName.hashCode,
                                color: theme.colorScheme.primary,
                                isPlaying: isPreviewing,
                                progress: widget.audioSession.progress,
                                progressListenable:
                                    widget.audioSession.progressListenable,
                                height: 22,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        JellyButton(
                          child: LiquidGlassCapsule(
                            tintColor: isPreviewing
                                ? theme.colorScheme.primary
                                : null,
                            child: IconButton(
                              key: const ValueKey('sound-picker-preview'),
                              tooltip: isPreviewing ? '停止试听' : '试听声音',
                              onPressed: _previewActionInFlight
                                  ? null
                                  : _togglePreview,
                              icon: Icon(
                                isPreviewing
                                    ? Icons.stop_circle_rounded
                                    : Icons.play_circle_fill_rounded,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              JellyButton(
                child: LiquidGlassCapsule(
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('sound-picker-import'),
                    onPressed: () =>
                        _closeWith(const _ImportSoundPickerResult()),
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('浏览本机音乐'),
                  ),
                ),
              ),
              if (widget.hasSound)
                JellyButton(
                  child: LiquidGlassCapsule(
                    child: TextButton.icon(
                      key: const ValueKey('sound-picker-remove'),
                      onPressed: () =>
                          _closeWith(const _RemoveSoundPickerResult()),
                      icon: const Icon(Icons.music_off_outlined),
                      label: const Text('移除当前声音'),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LiquidGlassCapsule(
            key: const ValueKey('sound-picker-search-glass'),
            radius: 22,
            elevation: 0.25,
            child: TextField(
              key: const ValueKey('sound-picker-search'),
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索内置音乐',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空搜索',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '内置音乐',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${options.length} / ${_availableOptions.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: options.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _availableOptions.isEmpty
                            ? '当前构建未包含内置音频，可导入本地音频，或保持静音运行。'
                            : '没有匹配的音乐',
                        key: const ValueKey('sound-picker-empty-message'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    key: const ValueKey('sound-picker-options-list'),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: options.length,
                    itemBuilder: (context, index) {
                      final option = options[index];
                      final selected =
                          option.assetPath == widget.selectedAssetPath;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: JellyButton(
                          borderRadius: BorderRadius.circular(18),
                          child: LiquidGlassSurface(
                            key: ValueKey(
                              'sound-picker-option-glass-${option.assetPath}',
                            ),
                            borderRadius: BorderRadius.circular(18),
                            tintColor: selected
                                ? theme.colorScheme.primary
                                : null,
                            enableBlur: false,
                            interactive: false,
                            elevation: selected ? 0.36 : 0.18,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                key: ValueKey(
                                  'sound-picker-option-${option.assetPath}',
                                ),
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => _closeWith(
                                  _BundledSoundPickerResult(option.assetPath),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        selected
                                            ? Icons.check_circle_rounded
                                            : Icons.music_note_rounded,
                                        size: 20,
                                        color: selected
                                            ? theme.colorScheme.primary
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Text(
                                          option.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _GlassAction extends StatelessWidget {
  const _GlassAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return JellyButton(child: LiquidGlassCapsule(radius: 22, child: child));
  }
}

String repeatRuleLabel(RepeatRule rule) {
  return switch (rule) {
    RepeatRule.none => '不重复',
    RepeatRule.weekly => '每周',
    RepeatRule.monthly => '每月',
    RepeatRule.yearly => '每年',
  };
}

String _formatDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

class _MilestonesEditor extends StatelessWidget {
  const _MilestonesEditor({
    required this.milestones,
    required this.enabled,
    required this.onAdd,
    required this.onRemove,
  });

  final List<CountdownMilestone> milestones;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!enabled) {
      return _GlassAction(
        child: ListTile(
          key: const ValueKey('milestones-disabled'),
          leading: const Icon(Icons.flag_outlined),
          title: const Text('重复倒数日暂不使用里程碑'),
          subtitle: const Text('切换为“不重复”后，就可以把大目标拆成带日期的小节点。'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (milestones.isEmpty)
          _GlassAction(
            child: Padding(
              key: const ValueKey('milestones-empty-hint'),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '把大目标拆成几个有日期的小节点，首页会优先显示下一个里程碑。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (var index = 0; index < milestones.length; index++) ...[
          if (index > 0 || milestones.isNotEmpty) const SizedBox(height: 8),
          _GlassAction(
            child: ListTile(
              key: ValueKey('milestone-row-$index'),
              dense: true,
              leading: Icon(
                Icons.flag_rounded,
                color: theme.colorScheme.primary,
              ),
              title: Text(
                milestones[index].label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(_formatDate(milestones[index].targetAt)),
              trailing: IconButton(
                key: ValueKey('remove-milestone-$index'),
                tooltip: '删除里程碑',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => onRemove(index),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        JellyButton(
          child: LiquidGlassCapsule(
            radius: 22,
            child: TextButton.icon(
              key: const ValueKey('add-milestone'),
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('添加里程碑'),
            ),
          ),
        ),
      ],
    );
  }
}

class _MilestoneDraft {
  const _MilestoneDraft({required this.label, required this.targetAt});

  final String label;
  final DateTime targetAt;
}

class _AddMilestoneDialog extends StatefulWidget {
  const _AddMilestoneDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_AddMilestoneDialog> createState() => _AddMilestoneDialogState();
}

class _AddMilestoneDialogState extends State<_AddMilestoneDialog> {
  late final TextEditingController _labelController;
  late DateTime _selectedDate;
  String? _errorText;
  bool _isPickingDate = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController();
    _selectedDate = widget.initialDate;
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    if (_isPickingDate) {
      return;
    }
    _isPickingDate = true;
    try {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        firstDate: widget.firstDate,
        lastDate: widget.lastDate,
      );
      if (picked != null && mounted) {
        setState(() => _selectedDate = DateUtils.dateOnly(picked));
      }
    } finally {
      _isPickingDate = false;
    }
  }

  void _submit() {
    if (_submitted) {
      return;
    }
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(() => _errorText = '请输入里程碑名称');
      return;
    }
    _submitted = true;
    Navigator.of(context)
        .pop(_MilestoneDraft(label: label, targetAt: _selectedDate));
  }

  void _cancel() {
    if (_submitted) {
      return;
    }
    _submitted = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: LiquidGlassSurface(
        borderRadius: BorderRadius.circular(28),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '添加里程碑',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '给这个阶段设一个名字和截止日期，首页会显示距离它还有多久。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('milestone-label'),
                controller: _labelController,
                autofocus: true,
                maxLength: 24,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.flag_outlined),
                  labelText: '阶段目标',
                  hintText: '例如：完成一轮复习',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 6),
              _GlassAction(
                child: ListTile(
                  key: const ValueKey('milestone-date'),
                  leading: const Icon(Icons.event_outlined),
                  title: const Text('目标日期'),
                  trailing: Text(_formatDate(_selectedDate)),
                  onTap: _pickDate,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: const ValueKey('milestone-cancel'),
                    onPressed: _cancel,
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    key: const ValueKey('milestone-save'),
                    onPressed: _submit,
                    child: const Text('添加'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(label, style: Theme.of(context).textTheme.titleSmall);
  }
}
