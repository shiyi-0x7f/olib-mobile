// 微信读书逐帧返回完整 Markdown。只清理正文中的引用标记，保留代码示例。
final _answerTokens = RegExp(
  r'(```[\s\S]*?(?:```|$)|~~~[\s\S]*?(?:~~~|$)|`[^`\n]*(?:`|$))'
  r'|\\?</?citation(?=[\s/>])[^>]*>',
  caseSensitive: false,
);

String wereadAnswerText(String markdown, {bool streaming = false}) {
  if (!markdown.contains('<') && !markdown.endsWith(r'\')) return markdown;
  final result = StringBuffer();
  var start = 0;
  for (final token in _answerTokens.allMatches(markdown)) {
    result.write(markdown.substring(start, token.start));
    if (token.group(1) != null) result.write(token.group(1));
    start = token.end;
  }

  // 一帧可能恰好结束在标签名、属性或转义符中间。
  var tail = markdown.substring(start);
  final last = tail.lastIndexOf('<');
  if (last >= 0) {
    final fragment = tail.substring(last).toLowerCase();
    if ((!fragment.contains('>') &&
            RegExp(r'^</?citation(?:\s|/|$)').hasMatch(fragment)) ||
        (streaming &&
            ('<citation'.startsWith(fragment) ||
                '</citation'.startsWith(fragment)))) {
      tail = tail.substring(0, last);
    }
  }
  if (streaming && tail.endsWith(r'\')) {
    tail = tail.substring(0, tail.length - 1);
  }
  result.write(tail);
  return result.toString();
}
