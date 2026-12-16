class ScriptTemplate {
  final String title;
  final String body;
  const ScriptTemplate(this.title, this.body);
}

const List<ScriptTemplate> kTemplates = [
  ScriptTemplate('YouTube intro', '''Hey everyone, welcome back to the channel!

[[smile, look at camera]]

Today I'm going to show you [topic], and by the end of this video you'll know exactly how to [result].

If you're new here, I make videos about [niche] every week, so consider subscribing so you don't miss the next one.

Let's get started.'''),
  ScriptTemplate('Live Q&A session', '''Hi everyone! Welcome to today's special Q&A session, where I'll be answering your most asked questions.

[[check chat]]

Before we begin, drop your questions in the comments and I'll get to as many as I can.

Let's jump into the first question.'''),
  ScriptTemplate('Product pitch (60 seconds)', '''Every day, [target customer] struggles with [problem].

That's why we built [product]. It helps you [main benefit] in [time or effort].

[[pause]]

Here's how it works. First, [step one]. Then, [step two]. And finally, [step three].

Customers like you have already [proof or result].

Try it today and see the difference for yourself.'''),
  ScriptTemplate('Class / lesson recording', '''Good morning, everyone, and welcome to today's lesson on [topic].

By the end of this session you will be able to:
first, [objective one];
second, [objective two];
and third, [objective three].

[[show slide 1]]

Let's start with a quick question: what do you already know about [topic]?'''),
  ScriptTemplate('Short-form video (Reels / Shorts)', '''Stop scrolling. Here is one thing about [topic] you need to know.

[[quick zoom]]

Most people think [common belief]. But the truth is [surprising fact].

Try this: [simple action].

Follow for more tips like this.'''),
  ScriptTemplate('Speech / toast opening', '''Good evening, everyone. Thank you all for being here.

[[pause, smile]]

For those who don't know me, my name is [name], and I have the honour of [role].

Tonight I want to share a few words about [subject].'''),
];

/// Estimated speaking time at ~150 words per minute.
String readTime(int words, {int wpm = 150}) {
  if (words == 0) return '0 s';
  final secs = (words / wpm * 60).round();
  final m = secs ~/ 60;
  final s = secs % 60;
  return m == 0 ? '$s s' : '$m min ${s.toString().padLeft(2, '0')} s';
}
