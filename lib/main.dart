import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const _ch = MethodChannel('focus/native');
const _dayNames = <int, String>{6: 'سبت', 7: 'أحد', 1: 'اثنين', 2: 'تلات', 3: 'أربع', 4: 'خميس', 5: 'جمعة'};
const _dayOrder = [6, 7, 1, 2, 3, 4, 5];
const _pNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
const _methods = ['الهيئة المصرية العامة للمساحة', 'رابطة العالم الإسلامي', 'أم القرى', 'كراتشي', 'أمريكا الشمالية'];
const _cities = <String, List<double>>{
  'القاهرة': [30.0444, 31.2357],
  'الجيزة': [30.0131, 31.2089],
  'الإسكندرية': [31.2001, 29.9187],
  'بورسعيد': [31.2653, 32.3019],
  'السويس': [29.9668, 32.5498],
  'المنصورة': [31.0409, 31.3785],
  'طنطا': [30.7865, 31.0004],
  'الزقازيق': [30.5877, 31.5020],
  'الفيوم': [29.3084, 30.8428],
  'المنيا': [28.1099, 30.7503],
  'أسيوط': [27.1809, 31.1837],
  'الأقصر': [25.6872, 32.6396],
  'أسوان': [24.0889, 32.8998],
  'الغردقة': [27.2579, 33.8116],
  'شرم الشيخ': [27.9158, 34.3300],
  'مكة المكرمة': [21.3891, 39.8579],
  'المدينة المنورة': [24.5247, 39.5692],
  'جدة': [21.4858, 39.1925],
  'الرياض': [24.7136, 46.6753],
  'دبي': [25.2048, 55.2708],
  'الدوحة': [25.2854, 51.5310],
  'الكويت': [29.3759, 47.9774],
  'عمّان': [31.9454, 35.9284],
  'بيروت': [33.8938, 35.5018],
  'دمشق': [33.5138, 36.2765],
  'بغداد': [33.3152, 44.3661],
  'الخرطوم': [15.5007, 32.5599],
  'الدار البيضاء': [33.5731, -7.5898],
  'الجزائر': [36.7538, 3.0588],
  'تونس': [36.8065, 10.1815],
};
const _lockMsg = 'وضع الصرامة شغّال: مينفعش تغيّر ده أثناء جلسة التركيز';

String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

String _dur(int mins) {
  final h = mins ~/ 60, m = mins % 60;
  if (h == 0) return '$m دقيقة';
  if (m == 0) return '$h ساعة';
  return '$h ساعة و$m دقيقة';
}

String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void _snack(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

Widget _card(BuildContext c, Widget child, {Color? color}) => Card(
      color: color,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );

class AppInfo {
  final String pkg, name;
  final Uint8List icon;
  AppInfo(this.pkg, this.name, this.icon);
}

class Sched {
  String name;
  Set<int> days;
  int start, end;
  bool on;
  Sched(this.name, this.days, this.start, this.end, [this.on = true]);

  Map<String, dynamic> toJson() =>
      {'name': name, 'days': (days.toList()..sort()), 'start': start, 'end': end, 'on': on};

  factory Sched.fromJson(Map<String, dynamic> j) => Sched(
        (j['name'] ?? 'جدول') as String,
        Set<int>.from((j['days'] as List).cast<int>()),
        j['start'] as int,
        j['end'] as int,
        (j['on'] ?? true) as bool,
      );
}

class Model extends ChangeNotifier {
  bool enabled = false, strict = false, accOn = false;
  Set<String> apps = {};
  List<Sched> scheds = [];
  int quickUntil = 0, minPer = 10, pauseUntil = 0;
  String pauseDay = '';
  bool prayerOn = false, hanafi = false;
  String city = 'القاهرة';
  double lat = 30.0444, lng = 31.2357;
  int method = 0, prayerMins = 20;
  List<bool> which = [true, true, true, true, true];
  Set<String> allow = {};
  List<int> ptimes = [];
  Map<String, dynamic> stats = {};
  List<AppInfo>? installed;
  String? appsError;

  Future<void> init() async {
    try {
      final s = await _ch.invokeMethod<String>('load');
      if (s != null && s.isNotEmpty) {
        final j = jsonDecode(s) as Map<String, dynamic>;
        enabled = (j['enabled'] ?? false) as bool;
        strict = (j['strict'] ?? false) as bool;
        quickUntil = (j['quickUntil'] ?? 0) as int;
        minPer = (j['minPer'] ?? 10) as int;
        pauseUntil = (j['pauseUntil'] ?? 0) as int;
        pauseDay = (j['pauseDay'] ?? '') as String;
        final p = j['prayer'];
        if (p is Map) {
          prayerOn = (p['on'] ?? false) as bool;
          hanafi = (p['hanafi'] ?? false) as bool;
          city = (p['city'] ?? city) as String;
          lat = ((p['lat'] ?? lat) as num).toDouble();
          lng = ((p['lng'] ?? lng) as num).toDouble();
          method = (p['method'] ?? 0) as int;
          prayerMins = (p['mins'] ?? 20) as int;
          final w = ((p['which'] ?? []) as List).cast<bool>().toList();
          if (w.length == 5) which = w;
          allow = Set<String>.from((p['allow'] ?? []) as List);
        }
        apps = Set<String>.from((j['apps'] ?? []) as List);
        scheds = ((j['schedules'] ?? []) as List)
            .map((e) => Sched.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
    await refresh();
    await loadApps();
  }

  Future<void> refresh() async {
    try {
      accOn = await _ch.invokeMethod<bool>('isEnabled') ?? false;
      final s = await _ch.invokeMethod<String>('stats');
      stats = (s == null || s.isEmpty) ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {}
    await calcTimes();
  }

  Future<void> calcTimes() async {
    try {
      final l = await _ch.invokeMethod<List<dynamic>>(
          'prayerTimes', {'lat': lat, 'lng': lng, 'method': method, 'hanafi': hanafi});
      ptimes = (l ?? []).cast<int>().toList();
    } catch (_) {
      ptimes = [];
    }
    notifyListeners();
  }

  Future<void> loadApps() async {
    appsError = null;
    notifyListeners();
    try {
      final l = await _ch.invokeMethod<List<dynamic>>('apps');
      installed = (l ?? []).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return AppInfo(m['pkg'] as String, m['name'] as String, m['icon'] as Uint8List);
      }).toList();
    } catch (_) {
      appsError = 'مقدرتش أجيب قائمة التطبيقات';
    }
    notifyListeners();
  }

  Future<void> save() async {
    notifyListeners();
    try {
      await _ch.invokeMethod('save', jsonEncode({
        'enabled': enabled,
        'strict': strict,
        'quickUntil': quickUntil,
        'minPer': minPer,
        'pauseUntil': pauseUntil,
        'pauseDay': pauseDay,
        'apps': apps.toList(),
        'schedules': scheds.map((s) => s.toJson()).toList(),
        'prayer': {
          'on': prayerOn,
          'hanafi': hanafi,
          'city': city,
          'lat': lat,
          'lng': lng,
          'method': method,
          'mins': prayerMins,
          'which': which,
          'allow': allow.toList(),
        },
      }));
    } catch (_) {}
    await calcTimes();
  }

  bool get quick => DateTime.now().millisecondsSinceEpoch < quickUntil;

  bool get paused => DateTime.now().millisecondsSinceEpoch < pauseUntil;

  int get prayerIdx {
    if (!prayerOn || ptimes.length != 5) return -1;
    final n = DateTime.now();
    final m = n.hour * 60 + n.minute;
    for (var i = 0; i < 5; i++) {
      if (!which[i]) continue;
      if ((m - ptimes[i] + 1440) % 1440 < prayerMins) return i;
    }
    return -1;
  }

  bool get active {
    if (prayerIdx >= 0) return true;
    if (paused) return false;
    if (quick) return true;
    if (!enabled) return false;
    final n = DateTime.now();
    final dow = n.weekday;
    final prev = dow == 1 ? 7 : dow - 1;
    final m = n.hour * 60 + n.minute;
    for (final s in scheds) {
      if (!s.on) continue;
      if (s.start <= s.end) {
        if (s.days.contains(dow) && m >= s.start && m < s.end) return true;
      } else if ((s.days.contains(dow) && m >= s.start) || (s.days.contains(prev) && m < s.end)) {
        return true;
      }
    }
    return false;
  }

  bool get locked => strict && active;

  int dayCount(DateTime d) {
    final m = stats[_key(d)];
    if (m is! Map) return 0;
    return m.values.fold<int>(0, (a, b) => a + (b as int));
  }
}

void main() => runApp(const App());

ThemeData _theme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E), brightness: b),
    );

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  final m = Model();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    m.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) m.refresh();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'مركّز',
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: Shell(m),
      );
}

class Shell extends StatefulWidget {
  final Model m;
  const Shell(this.m, {super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return ListenableBuilder(
      listenable: m,
      builder: (c, _) => Scaffold(
        appBar: AppBar(title: Text(['مركّز', 'الجداول', 'التطبيقات المقفولة (${m.apps.length})', 'الصلاة'][i])),
        body: [HomePage(m), SchedPage(m), AppsPage(m), PrayerPage(m)][i],
        floatingActionButton: i == 1
            ? FloatingActionButton.extended(
                onPressed: () => _editSched(c, m, null),
                icon: const Icon(Icons.add),
                label: const Text('جدول جديد'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => setState(() => i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.schedule_outlined), selectedIcon: Icon(Icons.schedule), label: 'الجداول'),
            NavigationDestination(icon: Icon(Icons.apps_outlined), selectedIcon: Icon(Icons.apps), label: 'التطبيقات'),
            NavigationDestination(icon: Icon(Icons.alarm_outlined), selectedIcon: Icon(Icons.alarm), label: 'الصلاة'),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final Model m;
  const HomePage(this.m, {super.key});
  @override
  State<HomePage> createState() => _HomeState();
}

class _HomeState extends State<HomePage> {
  Timer? _t;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _n++;
      if (_n % 5 == 0) widget.m.refresh();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _pause() {
    final m = widget.m;
    final today = _key(DateTime.now());
    if (m.pauseDay == today) {
      _snack(context, 'استخدمت استراحة النهاردة بالفعل');
      return;
    }
    m.pauseDay = today;
    m.pauseUntil = DateTime.now().millisecondsSinceEpoch + 5 * 60000;
    m.save();
  }

  void _quick(int mins) {
    final m = widget.m;
    if (m.apps.isEmpty) {
      _snack(context, 'اختار التطبيقات اللي عايز تقفلها الأول');
      return;
    }
    final end = DateTime.now().millisecondsSinceEpoch + mins * 60000;
    if (end > m.quickUntil) m.quickUntil = end;
    m.save();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final th = Theme.of(context);
    final active = m.active;
    final days = [for (var i = 6; i >= 0; i--) DateTime.now().subtract(Duration(days: i))];
    final counts = days.map(m.dayCount).toList();
    final mx = counts.reduce((a, b) => a > b ? a : b);
    final week = counts.fold<int>(0, (a, b) => a + b);
    final left = Duration(milliseconds: m.quickUntil - DateTime.now().millisecondsSinceEpoch);
    final pl = Duration(milliseconds: m.pauseUntil - DateTime.now().millisecondsSinceEpoch);

    return ListView(padding: const EdgeInsets.all(16), children: [
      if (!m.accOn)
        _card(
          context,
          color: th.colorScheme.errorContainer,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('لازم تفعّل خدمة مركّز', style: th.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('الخدمة دي هي اللي بتقفل التطبيقات اللي اخترتها وقت التركيز. مبتجمعش ولا بتبعت أي بيانات، والتطبيق شغّال بدون إنترنت.'),
            const SizedBox(height: 8),
            const Text('لو الخيار رمادي (أندرويد 13+): افتح معلومات التطبيق ← النقط التلاتة فوق ← "السماح بالإعدادات المقيّدة"، وبعدين ارجع فعّل الخدمة.'),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: () => _ch.invokeMethod('openAccessibility'), child: const Text('تفعيل الخدمة')),
              OutlinedButton(onPressed: () => _ch.invokeMethod('openAppInfo'), child: const Text('معلومات التطبيق')),
            ]),
          ]),
        ),
      _card(
        context,
        color: active ? th.colorScheme.primaryContainer : null,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(active ? Icons.lock : Icons.lock_open, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                m.prayerIdx >= 0
                    ? 'وقت صلاة ${_pNames[m.prayerIdx]}، كل التطبيقات متعطلة'
                    : m.paused
                        ? 'استراحة شغّالة، التطبيقات مفتوحة مؤقتًا'
                        : active
                        ? 'التركيز شغّال دلوقتي، التطبيقات المقفولة مش هتفتح'
                        : 'مفيش جلسة تركيز دلوقتي',
                style: th.textTheme.titleMedium,
              ),
            ),
          ]),
          if (m.paused) ...[
            const SizedBox(height: 8),
            Text('فاضل ${pl.inMinutes}:${(pl.inSeconds % 60).toString().padLeft(2, '0')}'),
            TextButton(
              onPressed: () {
                m.pauseUntil = 0;
                m.save();
              },
              child: const Text('رجّعني للتركيز'),
            ),
          ] else if (active && !m.strict && m.prayerIdx < 0)
            TextButton(onPressed: _pause, child: const Text('استراحة 5 دقايق (مرة في اليوم)')),
        ]),
      ),
      _card(
        context,
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تشغيل الجداول'),
          subtitle: Text(m.scheds.isEmpty ? 'مفيش جداول لسه، ضيف من تبويب الجداول' : '${m.scheds.length} جدول'),
          value: m.enabled,
          onChanged: (v) {
            if (!v && m.locked) {
              _snack(context, _lockMsg);
              return;
            }
            m.enabled = v;
            m.save();
          },
        ),
      ),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ركّز دلوقتي', style: th.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (m.quick) ...[
            Text('فاضل ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
                style: th.textTheme.headlineMedium),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                if (m.locked) {
                  _snack(context, _lockMsg);
                  return;
                }
                m.quickUntil = 0;
                m.save();
              },
              child: const Text('إنهاء الجلسة'),
            ),
          ] else
            Wrap(spacing: 8, children: [
              for (final x in [15, 30, 60, 120])
                ActionChip(label: Text(_dur(x)), onPressed: () => _quick(x)),
            ]),
        ]),
      ),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('إحصائيات آخر 7 أيام', style: th.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('محاولات فتح اتمنعت: النهاردة ${counts.last} | الأسبوع $week'),
          Text('وقت موفّر تقديري: ${_dur(week * m.minPer)}', style: th.textTheme.titleSmall),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${counts[i]}', style: const TextStyle(fontSize: 11)),
                  const SizedBox(height: 4),
                  Container(
                    height: mx == 0 ? 4.0 : 4.0 + 56.0 * counts[i] / mx,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: th.colorScheme.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_dayNames[days[i].weekday]!, style: const TextStyle(fontSize: 11)),
                ]),
              ),
          ]),
          const SizedBox(height: 8),
          Text(
            'التقدير = عدد المحاولات المحظورة × ${m.minPer} دقيقة لكل محاولة (متوسط بتحدده إنت).',
            style: th.textTheme.bodySmall,
          ),
        ]),
      ),
      _card(
        context,
        Column(children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('وضع الصرامة'),
            subtitle: const Text('أثناء الجلسة مينفعش توقف التركيز أو تعدّل الجداول والتطبيقات'),
            value: m.strict,
            onChanged: (v) {
              if (!v && m.locked) {
                _snack(context, _lockMsg);
                return;
              }
              m.strict = v;
              m.save();
            },
          ),
          const Divider(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('متوسط الوقت اللي كنت هتضيعه في كل محاولة: ${m.minPer} دقيقة'),
          ),
          Slider(
            value: m.minPer.toDouble(),
            min: 1,
            max: 30,
            divisions: 29,
            label: '${m.minPer}',
            onChanged: (v) {
              m.minPer = v.round();
              m.save();
            },
          ),
        ]),
      ),
    ]);
  }
}

Future<void> _editSched(BuildContext c, Model m, int? idx) async {
  if (idx != null && m.locked) {
    _snack(c, _lockMsg);
    return;
  }
  final r = await showModalBottomSheet<Sched>(
    context: c,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _Editor(idx == null ? null : m.scheds[idx]),
  );
  if (r == null) return;
  if (idx == null) {
    m.scheds.add(r);
  } else {
    m.scheds[idx] = r;
  }
  m.save();
}

class SchedPage extends StatelessWidget {
  final Model m;
  const SchedPage(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    if (m.scheds.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('مفيش جداول لسه.\nاضغط "جدول جديد" وحدد الأيام والوقت اللي عايز تتركز فيه.',
              textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: m.scheds.length,
      itemBuilder: (c, i) {
        final s = m.scheds[i];
        final d = _dayOrder.where(s.days.contains).map((x) => _dayNames[x]).join('، ');
        return Card(
          child: ListTile(
            onTap: () => _editSched(c, m, i),
            title: Text(s.name),
            subtitle: Text('${_hm(s.start)} ← ${_hm(s.end)}\n$d'),
            isThreeLine: true,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Switch(
                value: s.on,
                onChanged: (v) {
                  if (!v && m.locked) {
                    _snack(c, _lockMsg);
                    return;
                  }
                  s.on = v;
                  m.save();
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  if (m.locked) {
                    _snack(c, _lockMsg);
                    return;
                  }
                  m.scheds.removeAt(i);
                  m.save();
                },
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _Editor extends StatefulWidget {
  final Sched? s;
  const _Editor(this.s);
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final TextEditingController name = TextEditingController(text: widget.s?.name ?? 'مذاكرة');
  late Set<int> days = {...(widget.s?.days ?? _dayOrder.toSet())};
  late int start = widget.s?.start ?? 9 * 60;
  late int end = widget.s?.end ?? 17 * 60;
  String? err;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool isStart) async {
    final cur = isStart ? start : end;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60),
    );
    if (t == null) return;
    setState(() => isStart ? start = t.hour * 60 + t.minute : end = t.hour * 60 + t.minute);
  }

  void _ok() {
    if (days.isEmpty) {
      setState(() => err = 'اختار يوم واحد على الأقل');
      return;
    }
    if (start == end) {
      setState(() => err = 'وقت البداية والنهاية لازم يختلفوا');
      return;
    }
    final n = name.text.trim().isEmpty ? 'جدول' : name.text.trim();
    Navigator.pop(context, Sched(n, days, start, end, widget.s?.on ?? true));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الجدول')),
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            for (final d in _dayOrder)
              FilterChip(
                label: Text(_dayNames[d]!),
                selected: days.contains(d),
                onSelected: (v) => setState(() => v ? days.add(d) : days.remove(d)),
              ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(true),
                icon: const Icon(Icons.access_time),
                label: Text('من ${_hm(start)}'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(false),
                icon: const Icon(Icons.access_time_filled),
                label: Text('إلى ${_hm(end)}'),
              ),
            ),
          ]),
          if (end < start)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('الجدول هيكمل لحد اليوم اللي بعده.'),
            ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _ok, child: const Text('حفظ'))),
        ]),
      ),
    );
  }
}

class AppsPage extends StatefulWidget {
  final Model m;
  const AppsPage(this.m, {super.key});
  @override
  State<AppsPage> createState() => _AppsState();
}

class _AppsState extends State<AppsPage> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    if (m.appsError != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(m.appsError!),
          const SizedBox(height: 12),
          FilledButton(onPressed: m.loadApps, child: const Text('حاول تاني')),
        ]),
      );
    }
    final all = m.installed;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final list = all.where((a) => a.name.toLowerCase().contains(q.toLowerCase())).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'دوّر على تطبيق',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() => q = v),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? const Center(child: Text('مفيش تطبيقات مطابقة'))
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (c, i) {
                  final a = list[i];
                  return CheckboxListTile(
                    secondary: Image.memory(a.icon, width: 40, height: 40, gaplessPlayback: true),
                    title: Text(a.name),
                    value: m.apps.contains(a.pkg),
                    onChanged: (v) {
                      if (v == true) {
                        m.apps.add(a.pkg);
                      } else {
                        if (m.locked) {
                          _snack(c, _lockMsg);
                          return;
                        }
                        m.apps.remove(a.pkg);
                      }
                      m.save();
                    },
                  );
                },
              ),
      ),
    ]);
  }
}

class PrayerPage extends StatefulWidget {
  final Model m;
  const PrayerPage(this.m, {super.key});
  @override
  State<PrayerPage> createState() => _PrayerState();
}

class _PrayerState extends State<PrayerPage> {
  late final TextEditingController la = TextEditingController(text: widget.m.lat.toString());
  late final TextEditingController ln = TextEditingController(text: widget.m.lng.toString());

  @override
  void dispose() {
    la.dispose();
    ln.dispose();
    super.dispose();
  }

  bool _g() {
    if (widget.m.locked) {
      _snack(context, _lockMsg);
      return true;
    }
    return false;
  }

  double? _a() {
    final v = double.tryParse(la.text.trim());
    return (v != null && v.abs() <= 66) ? v : null;
  }

  double? _o() {
    final v = double.tryParse(ln.text.trim());
    return (v != null && v.abs() <= 180) ? v : null;
  }

  void _coords() {
    final a = _a(), o = _o();
    if (a == null || o == null || _g()) return;
    widget.m.lat = a;
    widget.m.lng = o;
    widget.m.save();
  }

  void _pickAllow() {
    final m = widget.m;
    final apps = m.installed;
    if (apps == null) {
      _snack(context, 'قائمة التطبيقات لسه بتتحمل');
      return;
    }
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('تطبيقات مستثناة'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: apps.length,
              itemBuilder: (_, i) {
                final a = apps[i];
                return CheckboxListTile(
                  secondary: Image.memory(a.icon, width: 36, height: 36, gaplessPlayback: true),
                  title: Text(a.name),
                  value: m.allow.contains(a.pkg),
                  onChanged: (v) {
                    if (v == true) {
                      m.allow.add(a.pkg);
                    } else {
                      if (_g()) return;
                      m.allow.remove(a.pkg);
                    }
                    m.save();
                    set(() {});
                  },
                );
              },
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم'))],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final th = Theme.of(context);
    final cityItems = [..._cities.keys, 'إدخال يدوي'];
    final manual = !_cities.containsKey(m.city);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _card(
        context,
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تعطيل كل التطبيقات وقت الصلاة'),
          subtitle: Text(
              'من وقت الأذان لمدة ${m.prayerMins} دقيقة. مستثنى: الهاتف ولوحة المفاتيح والشاشة الرئيسية، وأي تطبيق تضيفه في الاستثناءات. محتاج خدمة مركّز مفعّلة.'),
          value: m.prayerOn,
          onChanged: (v) {
            if (!v && _g()) return;
            m.prayerOn = v;
            m.save();
          },
        ),
      ),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('مواقيت النهاردة', style: th.textTheme.titleMedium),
          if (m.ptimes.length != 5)
            const Padding(padding: EdgeInsets.all(8), child: Text('جاري الحساب...'))
          else
            for (var i = 0; i < 5; i++)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(_pNames[i]),
                secondary: Text(_hm(m.ptimes[i]), style: th.textTheme.titleMedium),
                value: m.which[i],
                onChanged: (v) {
                  if (!v && _g()) return;
                  m.which[i] = v;
                  m.save();
                },
              ),
          const SizedBox(height: 4),
          Text(
            'المواقيت محسوبة تقريبيًا من الموقع وطريقة الحساب، وممكن تختلف دقيقة أو اتنين عن التقويم الرسمي.',
            style: th.textTheme.bodySmall,
          ),
        ]),
      ),
      _card(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            value: manual ? 'إدخال يدوي' : m.city,
            decoration: const InputDecoration(labelText: 'المدينة'),
            items: [for (final c in cityItems) DropdownMenuItem(value: c, child: Text(c))],
            onChanged: (v) {
              if (v == null || _g()) return;
              m.city = v;
              final c = _cities[v];
              if (c != null) {
                m.lat = c[0];
                m.lng = c[1];
                la.text = m.lat.toString();
                ln.text = m.lng.toString();
              }
              m.save();
            },
          ),
          if (manual) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: la,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(
                    labelText: 'خط العرض',
                    errorText: _a() == null ? 'بين -66 و 66' : null,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _coords();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: ln,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(
                    labelText: 'خط الطول',
                    errorText: _o() == null ? 'بين -180 و 180' : null,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _coords();
                  },
                ),
              ),
            ]),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            value: m.method,
            decoration: const InputDecoration(labelText: 'طريقة الحساب'),
            items: [for (var i = 0; i < _methods.length; i++) DropdownMenuItem(value: i, child: Text(_methods[i]))],
            onChanged: (v) {
              if (v == null || _g()) return;
              m.method = v;
              m.save();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('العصر بالمذهب الحنفي'),
            value: m.hanafi,
            onChanged: (v) {
              if (_g()) return;
              m.hanafi = v;
              m.save();
            },
          ),
          Text('مدة التعطيل بعد الأذان: ${m.prayerMins} دقيقة'),
          Slider(
            value: m.prayerMins.toDouble(),
            min: 5,
            max: 60,
            divisions: 11,
            label: '${m.prayerMins}',
            onChanged: (v) {
              if (_g()) return;
              m.prayerMins = v.round();
              m.save();
            },
          ),
        ]),
      ),
      _card(
        context,
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('تطبيقات مستثناة (${m.allow.length})'),
          subtitle: const Text('تفضل شغّالة وقت الصلاة، مثلًا تطبيق قرآن'),
          trailing: const Icon(Icons.chevron_left),
          onTap: _pickAllow,
        ),
      ),
    ]);
  }
}
