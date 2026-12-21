import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../l10n/l10n.dart';
import '../services/blob_store.dart';
import '../services/exporter.dart';
import 'ai_api.dart';

/// What the gallery should open when the user picks a result.
class AiOpenRequest {
  const AiOpenRequest(this.ora, this.name);
  final Uint8List ora;
  final String name;
}

/// AI characters: sign in with Apple, buy credits, send a reference picture,
/// get side/front puppet kits back and open them as artworks.
class AiScreen extends StatefulWidget {
  const AiScreen({super.key, this.blobs, this.api, this.available, this.listenPurchases = true});

  final BlobStore? blobs;

  /// Tests pass their own client and availability.
  final AiApi? api;
  final bool? available;
  final bool listenPurchases;

  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  late final AiApi _api = widget.api ?? AiApi(widget.blobs);
  late final bool _available =
      widget.available ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  bool _loading = true;
  bool _busy = false;
  AiUser? _user;
  List<AiJob> _jobs = <AiJob>[];
  Uint8List? _image;
  String _imageName = 'character.png';
  final Set<String> _views = <String>{'side', 'front'};
  Timer? _poll;
  StreamSubscription<List<PurchaseDetails>>? _purchases;
  final Map<String, Future<Uint8List>> _files = <String, Future<Uint8List>>{};

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _purchases?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      await _api.load();
      if (_available && widget.listenPurchases) _purchases = InAppPurchase.instance.purchaseStream.listen(_onPurchases);
      if (_api.signedIn) await _refresh();
    } catch (e) {
      _snack(tr.aiError('$e'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    final user = await _api.me();
    final jobs = await _api.jobs();
    if (!mounted) return;
    setState(() {
      _user = user;
      _jobs = jobs;
    });
    _schedulePoll();
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (_jobs.any((j) => j.active)) {
      _poll = Timer(const Duration(seconds: 4), () async {
        try {
          await _refresh();
        } catch (_) {
          _schedulePoll();
        }
      });
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, width: 460));
  }

  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code != AuthorizationErrorCode.canceled) _snack(tr.aiError(e.message));
    } catch (e) {
      _snack(tr.aiError('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------ account

  Future<void> _signIn() => _guard(() async {
        final cred = await SignInWithApple.getAppleIDCredential(scopes: const <AppleIDAuthorizationScopes>[]);
        final token = cred.identityToken;
        if (token == null) throw AiError(0, 'no identity token');
        await _api.signInWithApple(token);
        await _refresh();
      });

  Future<void> _signOut() async {
    await _api.signOut();
    setState(() {
      _user = null;
      _jobs = <AiJob>[];
    });
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.aiDeleteAccount),
        content: Text(context.l10n.aiDeleteAccountBody),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _guard(() async {
      await _api.deleteAccount();
      setState(() {
        _user = null;
        _jobs = <AiJob>[];
      });
    });
  }

  // ------------------------------------------------------------ purchases

  Future<void> _buy() => _guard(() async {
        final offered = await _api.products();
        final iap = InAppPurchase.instance;
        final res = await iap.queryProductDetails(offered.keys.toSet());
        final products = res.productDetails.toList()..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
        if (!mounted) return;
        final pick = await showModalBottomSheet<ProductDetails>(
          context: context,
          constraints: const BoxConstraints(maxWidth: 520),
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(title: Text(context.l10n.aiBuyTitle, style: const TextStyle(fontWeight: FontWeight.w600))),
                if (products.isEmpty) ListTile(title: Text(context.l10n.aiNoProducts)),
                for (final p in products)
                  ListTile(
                    leading: const Icon(Icons.auto_awesome),
                    title: Text(context.l10n.aiProductCredits(offered[p.id] ?? 0)),
                    trailing: FilledButton(onPressed: () => Navigator.pop(context, p), child: Text(p.price)),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
        if (pick == null) return;
        await iap.buyConsumable(
          purchaseParam: PurchaseParam(productDetails: pick, applicationUserName: _user?.appAccountToken),
        );
      });

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      try {
        if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
          if (!_api.signedIn) continue; // delivered again after sign-in
          final (added, user) = await _api.redeem(p.verificationData.serverVerificationData);
          if (mounted) setState(() => _user = user);
          if (added > 0) _snack(tr.aiBought(added));
        } else if (p.status == PurchaseStatus.error) {
          _snack(tr.aiPurchaseFailed(p.error?.message ?? '?'));
        }
        if (p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
      } catch (e) {
        // Not finished: StoreKit delivers it again next time.
        _snack(tr.aiPurchaseFailed('$e'));
      }
    }
  }

  // ------------------------------------------------------------ jobs

  Future<void> _pickImage() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() {
      _image = bytes;
      _imageName = f.name;
    });
  }

  Future<void> _generate() => _guard(() async {
        final (job, user) = await _api.createJob(_image!, _imageName, _views.toList()..sort((a, b) => b.compareTo(a)));
        setState(() {
          _user = user;
          _jobs = <AiJob>[job, ..._jobs];
          _image = null;
        });
        _schedulePoll();
      });

  Future<Uint8List> _file(String path) => _files.putIfAbsent(path, () => _api.file(path));

  Future<void> _openResult(AiJob job, String view) => _guard(() async {
        final ora = await _file(job.files[view]!['result.ora']!);
        if (!mounted) return;
        final name = '${context.l10n.aiButton} · ${view == 'side' ? context.l10n.aiViewSide : context.l10n.aiViewFront}';
        Navigator.of(context).pop(AiOpenRequest(ora, name));
      });

  Future<void> _shareResult(AiJob job, String view, Rect origin) => _guard(() async {
        final ora = await _file(job.files[view]!['result.ora']!);
        await shareFile(ora,
            mimeType: 'image/openraster', extension: 'ora', fileName: 'brushloom-ai-$view', origin: origin);
      });

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: const Color(0xFF1C1C1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1C1C1E),
        title: Text(l.aiTitle),
        actions: <Widget>[
          if (_user != null) ...<Widget>[
            Center(child: Text(l.aiCredits(_user!.credits), style: const TextStyle(fontWeight: FontWeight.w600))),
            const SizedBox(width: 8),
            TextButton.icon(onPressed: _busy ? null : _buy, icon: const Icon(Icons.add_shopping_cart), label: Text(l.aiBuy)),
            PopupMenuButton<String>(
              onSelected: (v) => v == 'out' ? _signOut() : _deleteAccount(),
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'out', child: Text(l.aiSignOut)),
                PopupMenuItem<String>(value: 'delete', child: Text(l.aiDeleteAccount)),
              ],
            ),
          ],
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : !_available
                ? _message(Icons.tablet_mac, l.aiOnlyIos)
                : _user == null
                    ? _signInView()
                    : _mainView(),
      ),
    );
  }

  Widget _message(IconData icon, String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(icon, size: 56, color: Colors.white24),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      );

  Widget _signInView() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            const Icon(Icons.auto_awesome, size: 56, color: Colors.lightBlueAccent),
            const SizedBox(height: 16),
            Text(context.l10n.aiIntro, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(context.l10n.aiSignIn, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              width: 280,
              child: SignInWithAppleButton(onPressed: _busy ? () {} : _signIn, style: SignInWithAppleButtonStyle.white),
            ),
          ]),
        ),
      );

  Widget _mainView() {
    final l = context.l10n;
    final cost = 1;
    final canRun = _image != null && _views.isNotEmpty && !_busy && (_user?.credits ?? 0) >= cost &&
        !_jobs.any((j) => j.active);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: <Widget>[
        Text(l.aiIntro, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          GestureDetector(
            onTap: _busy ? null : _pickImage,
            child: Container(
              width: 180,
              height: 220,
              decoration: BoxDecoration(
                color: const Color(0xFF2C2C2E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              clipBehavior: Clip.antiAlias,
              child: _image == null
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                      const Icon(Icons.add_photo_alternate_outlined, size: 40, color: Colors.white54),
                      const SizedBox(height: 8),
                      Text(l.aiPickImage, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
                    ])
                  : Image.memory(_image!, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(l.aiViews, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                for (final (v, label) in <(String, String)>[('side', l.aiViewSide), ('front', l.aiViewFront)])
                  FilterChip(
                    label: Text(label),
                    selected: _views.contains(v),
                    onSelected: (on) => setState(() => on ? _views.add(v) : _views.remove(v)),
                  ),
              ]),
              const SizedBox(height: 20),
              Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                FilledButton.icon(
                  onPressed: canRun ? _generate : null,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(l.aiGenerate(cost)),
                ),
                if (_image != null) TextButton(onPressed: _busy ? null : _pickImage, child: Text(l.aiChangeImage)),
                if ((_user?.credits ?? 0) < cost)
                  Text(l.aiNeedCredits, style: const TextStyle(color: Colors.orangeAccent)),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 28),
        Text(l.aiRecent, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (_jobs.isEmpty) Text(l.aiNoJobs, style: const TextStyle(color: Colors.white54)),
        for (final j in _jobs) _jobCard(j),
      ],
    );
  }

  Widget _jobCard(AiJob j) {
    final l = context.l10n;
    final status = switch (j.status) {
      'queued' => l.aiStatusQueued,
      'running' => l.aiStatusRunning,
      'done' => l.aiStatusDone,
      _ => l.aiStatusFailed,
    };
    return Card(
      color: const Color(0xFF2C2C2E),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[
            if (j.active)
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            Text(status, style: const TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            Text(MaterialLocalizations.of(context).formatShortDate(j.created),
                style: const TextStyle(color: Colors.white54)),
          ]),
          if (j.active) ...<Widget>[
            const SizedBox(height: 8),
            Text(l.aiWorking, style: const TextStyle(color: Colors.white70)),
          ],
          if (j.status == 'failed') ...<Widget>[
            const SizedBox(height: 8),
            Text(l.aiFailed(j.error == 'moderation' ? l.aiModeration : (j.error ?? '?')),
                style: const TextStyle(color: Colors.orangeAccent)),
          ],
          if (j.status == 'done')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(spacing: 16, runSpacing: 16, children: <Widget>[
                for (final v in j.files.keys) _result(j, v),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _result(AiJob j, String view) {
    final l = context.l10n;
    final files = j.files[view]!;
    final preview = files['pose.png'] ?? files['preview.png'];
    return SizedBox(
      width: 260,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(view == 'side' ? l.aiViewSide : l.aiViewFront, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 6),
        Container(
          height: 300,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          clipBehavior: Clip.antiAlias,
          child: preview == null
              ? const SizedBox.expand()
              : FutureBuilder<Uint8List>(
                  future: _file(preview),
                  builder: (context, snap) => snap.hasError
                      ? Center(child: Text(l.aiExpired, style: const TextStyle(color: Colors.black54)))
                      : snap.hasData
                          ? Image.memory(snap.data!, fit: BoxFit.contain)
                          : const Center(child: CircularProgressIndicator()),
                ),
        ),
        const SizedBox(height: 8),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
          FilledButton.tonal(onPressed: _busy ? null : () => _openResult(j, view), child: Text(l.aiOpen)),
          Builder(
            builder: (context) => IconButton(
              tooltip: l.aiShareOra,
              icon: const Icon(Icons.ios_share),
              onPressed: _busy
                  ? null
                  : () {
                      final box = context.findRenderObject()! as RenderBox;
                      _shareResult(j, view, box.localToGlobal(Offset.zero) & box.size);
                    },
            ),
          ),
        ]),
      ]),
    );
  }
}
