import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../../models/prescription.dart';
import '../../services/hive_service.dart';

typedef FinderEntry = ({String question, String? format, ReadingBag bag});

// 只记书目信息。请求配置、下载地址和认证信息不随记录写入。
class FinderJournal {
  FinderJournal(String account) : _key = 'finder.v1.$account' {
    final raw = HiveService.settingsBox.get(_key);
    if (raw is! Map) return;
    try {
      aiFirst = raw['ai'] == true;
      draws.addAll((raw['draws'] as List).map(_decode));
      for (final item in raw['queries'] as List) {
        queries.add((
          question: item['question'] as String,
          format: item['format'] as String?,
          bag: ReadingBag(
            diagnosis: item['intro'] as String,
            tips: (item['tips'] as List).map(_decode).toList(),
          ),
        ));
      }
    } on TypeError catch (e) {
      debugPrint('[Finder] Invalid history format: ${e.runtimeType}');
    }
  }
  final String _key;
  bool aiFirst = false;
  final draws = <ReadingTip>[];
  final queries = <FinderEntry>[];

  void rememberDraw(ReadingTip tip) {
    draws.removeWhere((old) => old.bookName == tip.bookName);
    draws.insert(0, tip);
    if (draws.length > 60) draws.removeLast();
    save();
  }

  void rememberList(FinderEntry entry) {
    queries.insert(0, entry);
    if (queries.length > 20) queries.removeLast();
    save();
  }

  void save() {
    unawaited(
      HiveService.settingsBox
          .put(_key, {
            'ai': aiFirst,
            'draws': draws.map(_encode).toList(),
            'queries': [
              for (final entry in queries)
                {
                  'question': entry.question,
                  'format': entry.format,
                  'intro': entry.bag.diagnosis,
                  'tips': entry.bag.tips.map(_encode).toList(),
                },
            ],
          })
          .catchError((Object e) {
            debugPrint('[Finder] History write failed: ${e.runtimeType}');
          }),
    );
  }

  static Map<String, dynamic> _encode(ReadingTip tip) {
    final b = tip.matchedBook;
    return {
      'title': tip.bookName,
      'author': tip.author,
      'category': tip.category,
      'reason': tip.reason,
      if (b != null)
        'book': {
          'id': b.id,
          'hash': b.hash,
          'title': b.title,
          'author': b.author,
          'cover': b.cover,
          'extension': b.extension,
          'publisher': b.publisher,
          'year': b.year,
          'filesize': b.filesize,
        },
    };
  }

  static ReadingTip _decode(dynamic value) {
    final b = value['book'];
    return ReadingTip(
      bookName: value['title'],
      author: value['author'],
      category: value['category'],
      reason: value['reason'],
      matchedBook: b == null
          ? null
          : Book.fromJson(Map<String, dynamic>.from(b as Map)),
    );
  }
}

class FinderDeck {
  final cards = <ReadingTip>[];
  final _seen = <String>{};

  void deal(
    Iterable<Book> recommendations,
    Iterable<Book> saved,
    List<ReadingTip> history,
  ) {
    final excluded = saved.map((b) => b.title.trim()).toSet();
    final pool = <String, ReadingTip>{};
    for (final b in recommendations) {
      final title = b.title.trim();
      if (title.isEmpty ||
          excluded.contains(title) ||
          b.isUserSavedBook == true) {
        continue;
      }
      final intro = (b.description ?? '')
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      pool.putIfAbsent(
        title,
        () => ReadingTip(
          bookName: title,
          author: b.author ?? '',
          category: b.publisher ?? '',
          reason: intro,
          matchedBook: b,
        ),
      );
    }
    if (pool.length < 7) {
      for (final (title, author, category, reason) in _classics) {
        if (!excluded.contains(title)) {
          pool.putIfAbsent(
            title,
            () => ReadingTip(
              bookName: title,
              author: author,
              category: category,
              reason: reason,
            ),
          );
        }
      }
    }
    cards.clear();
    if (pool.isEmpty) return;
    if (history.isNotEmpty && pool.length > 1) {
      pool.remove(history.first.bookName);
    }
    if (pool.keys.every(_seen.contains)) _seen.clear();
    cards.addAll(pool.values.where((b) => !_seen.contains(b.bookName)));
    cards.shuffle();
  }

  ReadingTip draw(int index) {
    final card = cards.removeAt(index);
    _seen.add(card.bookName);
    return card;
  }
}

const _classics = [
  ('瓦尔登湖', '亨利·戴维·梭罗', '自然随笔', '去湖边听冰裂，看豆苗长，给忙碌的日子留一点空白。'),
  ('山茶文具店', '小川糸', '小说', '镰仓小店里的代笔人，替陌生人写下难以开口的事。睡前读一封信就好。'),
  ('山居岁月', '彼得·梅尔', '旅行随笔', '从冬日的寒风到夏天的长桌晚餐，去普罗旺斯住一年。'),
  ('小王子', '圣埃克苏佩里', '童话', '一颗星球，一次相遇。短小的章节适合慢慢读，也适合回头重读。'),
  ('看不见的城市', '伊塔洛·卡尔维诺', '小说', '每座城只占几页。随手翻开，像在入睡前做了一场关于城市的梦。'),
  ('悉达多', '赫尔曼·黑塞', '小说', '主人公一次次放下已有的答案，最后在河流边学会倾听自己。'),
  ('月亮与六便士', '毛姆', '小说', '一位画家为理想抛下安稳生活。你可以一边读，一边想想自己愿意付出什么。'),
  ('观看之道', '约翰·伯格', '艺术', '从熟悉的广告和油画入手，看看图像究竟怎样影响我们的判断。'),
  ('艺术的故事', '贡布里希', '艺术史', '沿着艺术家遇到的具体问题读下去，慢慢看懂风格为什么会变化。'),
  ('设计中的设计', '原研哉', '设计', '从纸张和日用品出发，练习发现那些一直被忽略的细节。'),
  ('给青年诗人的信', '里尔克', '书信', '十封写给年轻人的信，谈创作、孤独，也谈怎样与暂时没有答案的问题共处。'),
  ('时间简史', '史蒂芬·霍金', '科普', '从时间的方向到黑洞，试着把熟悉的日常放到宇宙尺度下重新看一遍。'),
  ('从一到无穷大', '乔治·伽莫夫', '科普', '从数数和几何游戏进入物理世界，适合喜欢边读边动手推想的人。'),
  ('乡土中国', '费孝通', '社会学', '从亲缘和乡土生活中的细节，看看人际关系怎样塑造社会。'),
  ('人间草木', '汪曾祺', '散文', '花草、吃食和故乡的旧事，平淡的口吻里藏着对日常生活的珍惜。'),
  ('宇宙', '卡尔·萨根', '科普', '从地球上的一个普通夜晚出发，回望人类探索星空的漫长旅程。'),
];
