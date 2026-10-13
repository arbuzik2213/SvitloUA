import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../sources/news.dart';
import '../theme.dart';
import '../widgets/pressable.dart';
import '../i18n.dart';

/// Повідомлення обленерго, прочитане прямо в застосунку.
class ArticleScreen extends StatefulWidget {
  const ArticleScreen({super.key, required this.item});
  final NewsItem item;

  @override
  State<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends State<ArticleScreen> {
  String? _text;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final t = await fetchArticle(widget.item.url);
      if (mounted) setState(() => _text = t);
    } catch (e) {
      if (mounted) {
        setState(() => _error = tr('Не вдалося завантажити повідомлення.'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = widget.item;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.back, color: p.ink, size: 22),
                    const SizedBox(width: 2),
                    Text(tr('Назад'), style: body(16, color: p.ink)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (n.date != null)
              Text(kyivDateWithYear(n.date!).toUpperCase(),
                  style: label(p.muted)),
            const SizedBox(height: 8),
            Text(n.title, style: display(22, color: p.ink, height: 1.25)),
            const SizedBox(height: 20),
            if (_text == null && _error == null)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CupertinoActivityIndicator()),
              )
            else if (_error != null) ...[
              Text(_error!, style: body(15, color: p.muted)),
              const SizedBox(height: 12),
              Pressable(
                onTap: _load,
                child: Text(tr('Ще раз'),
                    style: body(15.5, weight: FontWeight.w600, color: p.ink)
                        .copyWith(decoration: TextDecoration.underline)),
              ),
            ] else
              Text(
                _text!.isEmpty ? tr('Повідомлення без тексту.') : _text!,
                style: body(16, color: p.ink, height: 1.55),
              ),
          ],
        ),
      ),
    );
  }
}
