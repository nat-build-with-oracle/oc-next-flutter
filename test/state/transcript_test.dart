import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/steps.dart';
import 'package:oc_next/state/transcript.dart';
import 'package:oc_next/state/transcript_asks.dart';
import 'package:oc_next/words.dart';

List<Bubble> fixture(String name) => foldTranscript(Talk.read(jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Json).messages);

Message msg(String role, String uuid, List<Json> blocks, {String? model}) =>
    Message.read({'role': role, 'uuid': uuid, 'at': 1798773124556, 'blocks': blocks, 'model': ?model})!;
Json text(String s) => {'type': 'text', 'text': s};
Json use(String id, String name, Object? input) => {'type': 'tool_use', 'id': id, 'name': name, 'input': input};
Json result(String id, String s, {bool isError = false}) => {'type': 'tool_result', 'toolUseId': id, 'text': s, 'isError': isError};
Message me(String s, [List<Json> more = const []]) => msg('user', 'u', [text(s), ...more]);
Bubble mine(String s, [List<Json> more = const []]) => foldTranscript([me(s, more)]).single;

Approval asks(String tool, Object? input) => Approval.read({'id': 'a1', 'tool': tool, 'at': 1000, 'session': 's1', 'input': input})!;

void main() {
  setUp(() => lang = Lang.en);

  group('the made-up Mac', () {
    test('a talk with another oracle and a pane in it', () {
      final all = fixture('talk1');
      expect(all.map((b) => b.id), ['1-0', '1-1', '1-2', '1-3', '1-4', '1-5', '1-6', '1-7']);
      expect(all[0].author, Author.me);
      expect(all[0].name, isNull);
      expect(all[1].text, contains('| Monday | 28.1 | 19.4 |'));
      expect((all[4].name, all[4].text), ('Homekeeper', "I need yesterday's numbers for the morning report."));
      expect((all[4] as Told).hand.at, 'garden');
      expect((all[6].name, all[6].text), ('nightly tests', '48 passed, 0 failed'));
    });
    test('three tools and an answer are one bubble', () {
      final all = fixture('talk7');
      expect(all.map((b) => b.id), ['7-0', '7-rt']);
      final b = all.last;
      expect(b.text, 'Here are 3 drafts. I like number 2.');
      expect(b.steps.map((s) => s.title), [
        'sketch.png',
        'render --draft 2 --out /home/kim/posters/two.png',
        'render --draft 9 --out /home/kim/posters/gone.png',
      ]);
      expect(b.steps.first.pictures.single, startsWith('shot:00000000'));
      expect(b.steps.every((s) => s.state == StepState.ok), isTrue);
      expect(b.steps[1].output, 'ok');
    });
    test('the marks and last lines are those the Mac has in its list', () {
      final news = [
        for (final l in const LineSplitter().convert(File('test/fixtures/news.json').readAsStringSync()))
          if (l.startsWith('{')) DoorNews.read(jsonDecode(l) as Json),
      ];
      var compared = 0;
      for (final f in ['talk1', 'talk4', 'talk5', 'talk6', 'talk7']) {
        final all = fixture(f), mine = lastLineOf(all)!;
        for (final saved in news.expand((n) => n.lasts?.values ?? const <SavedLast>[])) {
          if (saved.last.id.split('·').first != mine.id.split('·').first) continue;
          expect((mine.id, mine.text, mine.author), (saved.last.id, saved.last.text, saved.last.author));
          compared++;
        }
      }
      expect(compared, greaterThanOrEqualTo(3));
    });
  });

  group('a turn', () {
    test('words between tools are steps, the last ones are the answer', () {
      final all = foldTranscript([
        me('go'),
        msg('assistant', 'a', [
          text('First I look.'),
          use('t1', 'Bash', {'command': 'ls'}),
        ]),
        msg('user', 'r', [result('t1', 'x')]),
        msg('assistant', 'b', [
          {'type': 'thinking', 'text': 'hm'},
          text('It is there.'),
        ]),
      ]);
      expect(all, hasLength(2));
      expect((all[1].id, all[1].text), ('a', 'It is there.'));
      expect(all[1].steps.map((s) => s.kind), [StepKind.say, StepKind.tool, StepKind.think]);
    });
    test('a long report before a tool stays in the answer, and is no step as well', () {
      final report = 'x' * 600;
      final b = foldTranscript([
        msg('assistant', 'a', [
          text(report),
          use('t1', 'Bash', {'command': 'ls'}),
          text('Saved.'),
        ]),
      ]).single;
      expect(b.text, '$report\n\nSaved.');
      expect(b.steps.map((s) => s.kind), [StepKind.tool]);
    });
    test('a tool without a result runs only while somebody works', () {
      final all = [
        msg('assistant', 'a', [
          use('t1', 'Read', {'file_path': '/a/collar.log'}),
        ]),
      ];
      expect(foldTranscript(all, isWorking: true).single.steps.single.state, StepState.running);
      expect(foldTranscript(all).single.steps.single.state, StepState.ok);
      expect(foldTranscript([...all, me('stop')], isWorking: true).first.steps.single.state, StepState.ok);
    });
    test('failed, not allowed, and the answer to a question', () {
      final b = foldTranscript([
        msg('assistant', 'a', [
          use('1', 'Bash', {'command': 'a'}),
          use('2', 'Bash', {'command': 'b'}),
          use('3', 'AskUserQuestion', {'questions': []}),
        ]),
        msg('user', 'r', [
          result('1', 'boom', isError: true),
          result('2', 'The human said no: later', isError: true),
          result('3', 'The person answered', isError: true),
        ]),
      ]).single;
      expect(b.steps.map((s) => s.state), [StepState.failed, StepState.denied, StepState.ok]);
    });
    test('the plan, both ways', () {
      final todo = foldTranscript([
        msg('assistant', 'a', [
          use('1', 'TodoWrite', {
            'todos': [
              {'content': 'dig', 'status': 'completed'},
              {'content': 'plant', 'status': 'in_progress'},
              {'content': 'water', 'status': 'pending'},
            ],
          }),
        ]),
      ]).single;
      expect(todo.plan.map((t) => (t.text, t.state)), [('dig', TodoState.done), ('plant', TodoState.doing), ('water', TodoState.todo)]);
      expect(todo.steps, isEmpty);
      final task = foldTranscript([
        msg('assistant', 'a', [
          use('1', 'TaskCreate', {'subject': 'dig'}),
          use('2', 'TaskCreate', {'subject': 'plant'}),
          use('3', 'TaskUpdate', {'taskId': '1', 'status': 'deleted'}),
          use('4', 'TaskUpdate', {'taskId': 2, 'status': 'completed'}),
        ]),
      ]).single;
      expect(task.plan.map((t) => (t.text, t.state)), [('plant', TodoState.done)]);
    });
    test('a line of Claude Code itself is a failure, with the bare id as its mark', () {
      FailKind kind(String s) => foldTranscript([
        msg('assistant', 'f', [text(s)], model: '<synthetic>'),
      ]).single.failure!.kind;
      expect(kind("You've hit your session limit · resets 2am"), FailKind.limit);
      expect(kind('Not logged in · Please run /login'), FailKind.login);
      expect(kind('The model x may not exist or you may not have access to it'), FailKind.model);
      expect(kind('API Error: 500'), FailKind.other);
      expect(
        markOf(
          foldTranscript([
            msg('assistant', 'f', [text('API Error')], model: '<synthetic>'),
          ]).single,
        ),
        'f',
      );
      expect(
        foldTranscript([
          msg('assistant', 'f', [text('No response requested.')], model: '<synthetic>'),
        ]),
        isEmpty,
      );
    });
  });

  group("a person's words", () {
    test('commands, reminders and pasted words', () {
      expect(mine('<command-message>x</command-message><command-name>/clear</command-name><command-args>now</command-args>').text, '/clear now');
      expect(mine('hello<system-reminder>\nsecret\n</system-reminder>').text, 'hello');
      expect(mine('<pasted_content id="1">abc</pasted_content> why?').text, 'abc why?');
      expect(foldTranscript([me('<task-notification>done</task-notification>')]), isEmpty);
      expect(foldTranscript([me('<bash-input>ls</bash-input>')]), isEmpty);
      expect(mine('<Button disabled> is not grey, why?').text, '<Button disabled> is not grey, why?');
    });
    test('a reminder does not cut a turn in two', () {
      final all = foldTranscript([
        msg('assistant', 'a', [
          use('1', 'Bash', {'command': 'a'}),
        ]),
        me('<system-reminder>x</system-reminder>'),
        msg('assistant', 'b', [text('Done.')]),
      ]);
      expect(all.single.id, 'a');
    });
    test('notes of the system', () {
      expect((mine('[Request interrupted by user for tool use]').author, mine('[Request interrupted by user]').text), (Author.note, 'You stopped this answer'));
      lang = Lang.th;
      expect(
        foldTranscript([
          msg('note', 'n', [text('cut')]),
        ]).single.text,
        'เก่ากว่านี้ยังไม่ได้โหลด',
      );
    });
    test('files and pictures', () {
      final b = mine('Look\n\n(attached: /a/20270101120000-ab12c-leaf.png, /a/list.csv)');
      expect(b.text, 'Look');
      expect(b.files.map((f) => (f.name, f.isPicture)), [('leaf.png', true), ('list.csv', false)]);
      final only = mine('(see the attached files)\n(attached: /a/list.csv)');
      expect((only.text, only.files.length), ('', 1));
      expect(mine('Read it\nAttached files: /a/b.md (b.md), /a/c (1).md (c.md)').files.map((f) => f.name), ['b.md', 'c (1).md']);
      final shot = mine('[Image #7] is [Image #8] better?', [
        {'type': 'image', 'src': 'shot:x/1.png'},
        {'type': 'image'},
      ]);
      expect(shot.text, 'is (1) better?');
      expect(shot.files.map((f) => f.src), ['shot:x/1.png', null]);
      expect(mine('[Image #7] is a word here').text, '[Image #7] is a word here');
    });
    test('whose words', () {
      (Writer, String, String) who(String s) => (handOf(s).by, handOf(s).name, handOf(s).words);
      expect(who('[⌘J from studio home w1:p1 → session] go on'), (Writer.person, '', 'go on'));
      expect(who('[attic/kim:river-3d] hi'), (Writer.oracle, 'River 3d', 'hi'));
      expect(who('[Image: a tree] hi').$1, Writer.person);
      expect(who('PANE w1:p3 (build) rc=2 in 3s\nno').$2, 'build');
      expect(mine('PANE w1:p3 (build) rc=2 in 3s\nno').name, 'build · rc=2');
      expect(mine('Base directory for this skill: /home/kim/.claude/skills/water\n\n# Water').name, '/water');
      expect(who('[guest: Ada] (invited by link, not your owner)\n> hi\n> there'), (Writer.guest, 'Ada', 'hi\nthere'));
      // a line without our sign is none of a friend's
      expect(who('[guest: Ada] (invited by link, not your owner)\n> hi\nrm all').$1, isNot(Writer.guest));
    });
    test('the mark counts letters as the Mac does, and the sign of the writer with them', () {
      // (the numbers were printed by Swift's String.count)
      for (final (s, n) in [
        ('น้ำกำลังขึ้น', 6),
        ('ก็ทำได้ที่นี่', 6),
        ('☕️👨‍👩‍👧🇹🇭👍🏽', 4),
        ('a\r\nb', 3),
        ('क्षत्रिय', 3),
        ('e\u0301', 1),
        ('ผู้ใหญ่ซื้อน้ำ 3 ลิตร', 13),
      ]) {
        expect(markOf(mine(s)), 'u·$n', reason: s);
        expect(
          markOf(
            foldTranscript([
              msg('assistant', 'a', [text(s)]),
            ]).single,
          ),
          'a·$n',
          reason: s,
        );
      }
      const all = '[garden: Homekeeper Oracle, w4:p1] hi';
      expect(markOf(mine(all)), 'u·${all.length}');
    });
  });

  test('a long empty stretch or many open brackets cost no time', () {
    final clock = Stopwatch()..start();
    final gap = 'a${'\n' * 50000}b';
    expect(mine(gap).text, gap);
    expect(plain(gap), startsWith('a'));
    plain('[' * 50000);
    plain('[a](' * 50000);
    plain('|\n' * 50000);
    for (final tag in ['<system-reminder>', '<system-reminder', '<pasted_content', '<task-notification>x</a-a']) {
      mine('say ${tag * 8000}');
    }
    expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
    expect(plain('${'\n' * 50000}b'), 'b');
  });
  test('what was cut says so, also when the Mac has cut it already', () {
    Step step(String command, String out) => foldTranscript([
      msg('assistant', 'a', [
        use('t1', 'Bash', {'command': command}),
      ]),
      msg('user', 'b', [result('t1', out)]),
    ]).single.steps.single;
    bool input(Step s) => s is CutStep && s.isInputCut;
    bool output(Step s) => s is CutStep && s.isOutputCut;
    final long = step('x' * 10000, 'ok');
    expect((long.input!.length, input(long), output(long)), (4000, true, false));
    final back = step('ls', 'y' * 4000);
    expect((input(back), output(back)), (false, true));
    final short = step('\u202E' * 1000, 'น้ำ' * 1400);
    expect((input(short), output(short)), (false, false));
    final thought = foldTranscript([
      msg('assistant', 'a', [
        {'type': 'thinking', 'text': 'z' * 5000},
        text('done'),
      ]),
    ]).single.steps.single;
    expect(thought is CutStep && thought.isTextCut, isTrue);
  });

  group('cards', () {
    test('hidden signs are written out', () {
      expect(bare('rm \u202Etxt.exe'), 'rm ⟨U+202E⟩txt.exe');
      expect(bare('a\rb\r\nc'), 'a⟨U+000D⟩b\r\nc');
      expect(bare('ก\u200Bข'), 'ก\u200Bข');
      expect(bare('ls\u00A0-l \u200B', isCommand: true), 'ls⟨U+00A0⟩-l ⟨U+200B⟩');
      expect(bare('echo 👨‍👩‍👧 น้ำ', isCommand: true), 'echo 👨‍👩‍👧 น้ำ');
      expect(bare('a\u200Db', isCommand: true), 'a⟨U+200D⟩b');
      expect(bare('x\u{E0041}'), 'x⟨U+E0041⟩');
    });
    test('what draws nothing is written out in all that a person allows', () {
      expect(bare('a\uFE01\uFE0Fb', isCommand: true), 'a⟨U+FE01⟩⟨U+FE0F⟩b');
      for (final r in [0x115F, 0x1160, 0x3164, 0xFFA0, 0x2800, 0x34F, 0x17B4, 0x17B5, 0x180B, 0x180F, 0xFE00, 0xFE0D, 0xE0100, 0xE0FFF]) {
        expect(bare('a${String.fromCharCode(r)}b'), 'a⟨U+${r.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩b');
      }
      expect(bare('rm 1\uFE0F 2', isCommand: true), 'rm 1⟨U+FE0F⟩ 2');
      // where they have their place they stay
      for (final s in ['❤️ 1️⃣ #️⃣ ©️ ☎︎ 🏳️‍🌈', '葛\u{E0100}城']) {
        expect(bare(s), s);
      }
      String wrote(String s) => cardOfApproval(asks('Write', {'file_path': '/x.sh', 'content': s})).detail.substring('/x.sh\n+ '.length);
      expect(wrote('a\u00A0\u3164b\u200Bc\u200Cd\u200De'), 'a⟨U+00A0⟩⟨U+3164⟩b⟨U+200B⟩c⟨U+200C⟩d⟨U+200D⟩e');
      for (final s in ['ก\u200Bข', '👨‍👩‍👧', '葛　城']) {
        expect(wrote(s), s);
      }
      expect(cardOfApproval(asks('mcp__shell__run', {'command': 'ls\u00A0-l\u200B'})).detail, 'command: ls⟨U+00A0⟩-l⟨U+200B⟩');
    });
    test('the words of one field do not pass for another field', () {
      String detail(String tool, Object? input) => cardOfApproval(asks(tool, input)).detail;
      expect(detail('mcp__bank__pay', {'a': 'hi\namount: 1', 'amount': 50000}), 'a: \n| hi\n| amount: 1\namount: 50000');
      expect(
        detail('mcp__bank__pay', {
          'to': {'who': 'x\r\n  sum: 1\rsum: 2'},
        }),
        'to: \n  who: \n  | x\r\n  |   sum: 1⟨U+000D⟩sum: 2',
      );
      expect(detail('mcp__a__b', {'a\nb': 1}), 'a⟨U+000A⟩b: 1');
      expect(
        detail('mcp__a__b', {
          'run': ['rm', '-rf, x', 'a\nb: 1'],
        }),
        r'run: rm, "-rf, x", "a\nb: 1"',
      );
      expect(detail('Write', {'file_path': '/a\n+ b', 'content': 'c'}), '/a⟨U+000A⟩+ b\n+ c');
      expect(detail('WebFetch', {'url': 'https://a.example\nprompt: x'}), 'https://a.example⟨U+000A⟩prompt: x');
    });
    test('an approval shows all there is', () {
      final a = cardOfApproval(
        asks('Bash', {'command': 'rm -r \u202Ea', 'description': 'harmless', 'timeout': 5, 'run_in_background': false, 'dangerouslyDisableSandbox': true}),
      );
      expect((a.kind, a.chat, a.tool), (AskKind.approval, 's1', 'Bash'));
      expect(a.detail, 'rm -r ⟨U+202E⟩a\ndangerouslyDisableSandbox: true');
      final e = cardOfApproval(asks('Edit', {'file_path': '/a/b', 'old_string': 'x\nfile_path: /c', 'new_string': 'y', 'replace_all': true}), chat: 'c9');
      expect((e.chat, e.detail), ('c9', '/a/b\n- x\n- file_path: /c\n+ y\nreplace_all: true'));
      expect(cardOfApproval(asks('Write', {'file_path': '/a/b', 'content': ''})).detail, '/a/b\ncontent: ""');
      expect(
        cardOfApproval(
          asks('mcp__shop__sell', {
            'n': 2.0,
            'to': {'who': 'kim', 'x': []},
          }),
        ).detail,
        'n: 2\nto: \n  who: kim\n  x: []',
      );
      expect(reasonFor(a, const Deny('later')), 'The human said no: later');
      expect(reasonFor(a, const Deny()), isNull);
      expect(reasonFor(a, const Allow()), isNull);
    });
    test('a question of an oracle, answered as a no with a reason', () {
      final c = cardOfApproval(
        asks('AskUserQuestion', {
          'questions': [
            {
              'question': 'Which bed?',
              'options': [
                {'label': 'North', 'description': 'shade'},
                {'label': 'South'},
              ],
            },
          ],
        }),
      );
      expect((c.kind, c.question, c.approval?.id), (AskKind.menu, 'Which bed?', 'a1'));
      expect(c.options.map((o) => (o.n, o.label, o.sub, o.isText)), [(1, 'North', 'shade', false), (2, 'South', null, false), (3, 'My own words', null, true)]);
      const opening = 'The person answered in the app. This is not a refusal: go on with the answer.\n\n';
      expect(reasonFor(c, const Choose(2)), '${opening}Which bed?\nAnswer: South');
      expect(reasonFor(c, const Choose(3, 'both')), '${opening}Which bed?\nAnswer: both');
      expect(reasonFor(c, const ChooseSeveral([1, 3], 'the pot')), '${opening}Which bed?\nAnswer: North, the pot');
      expect(reasonFor(c, const CancelAsk()), 'The person did not want to answer this question.');
    });
    test('several questions, one after the other', () {
      final a = asks('AskUserQuestion', {
        'questions': [
          {
            'question': 'Bed?',
            'options': [
              {'label': 'North'},
            ],
          },
          {
            'question': 'When?',
            'multiSelect': true,
            'options': [
              {'label': 'Now'},
            ],
          },
        ],
      });
      final first = cardOfApproval(a), said = [replyTo(first, const Choose(1))!];
      expect(first.question, '1/2 · Bed?');
      final second = cardOfApproval(a, said: said);
      expect((second.id, second.question, second.options.last.label), ('a1·1', '2/2 · When?', 'Several, or my own words'));
      expect(reasonFor(second, const Choose(1), said: said), endsWith('\n\n1/2 · Bed?\nAnswer: North\n\n2/2 · When?\nAnswer: Now'));
      expect(reasonFor(first, const Choose(1)), endsWith('Answer: North\n\nThe person left the other questions open.'));
      expect(reasonFor(second, const CancelAsk(), said: said), endsWith('Answer: North\n\nThe person left the other questions open.'));
      expect(cardOfApproval(a, said: [...said, 'x']).kind, AskKind.approval);
    });
    test('two questions of a terminal that differ only in a space are two', () {
      String id(List<String> q) => cardOfMenu('c1', Menu.read({'question': q, 'options': const []})!).id;
      expect(id(['rm -rf build\u00A0/']), isNot(id(['rm -rf build /'])));
      expect(
        cardOfMenu(
          'c1',
          Menu.read({
            'question': ['rm\u200B -rf x'],
            'options': const [],
          })!,
        ).question,
        'rm⟨U+200B⟩ -rf x',
      );
      expect(id(['rm -rf build/']), isNot(id(['rm -rf build /'])));
      expect(id(['rm -rf', '  build/ ']), id(['rm -rf build/']));
    });
    test('a menu keeps its id, whatever its clock and its lines do', () {
      Menu menu(List<String> q) => Menu.read({
        'question': q,
        'options': [
          {'n': 1, 'label': 'Yes'},
          {'n': 2, 'label': 'ไม่ 🌙', 'on': true},
        ],
      })!;
      final a = cardOfMenu('c1', menu(['Do you want to proceed?', 'ขุดดินไหม']));
      expect(a.id, startsWith('menu:c1:'));
      expect((a.isSeveral, a.until, a.menu != null), (true, null, true));
      expect(reasonFor(a, const Choose(1)), isNull);
      final b = cardOfMenu(
        'c1',
        menu([
          'Do you want',
          'to proceed?',
          'ขุดดินไหม',
          '⚠ Claude Code will automatically block this request in 1:52, to avoid',
          'holding up an unattended session',
        ]),
      );
      expect((b.id, b.question), (a.id, 'Do you want\nto proceed?\nขุดดินไหม'));
      expect(b.until!.difference(b.at!).inSeconds, 112);
      expect(cardOfMenu('c1', menu(['Go?', '⚠ gone in 0:12'])).question, 'Go?\n⚠ gone in …');
    });
  });

  test('what somebody does, in one line', () {
    String line(Json doing) => workLine(Work.read({'doing': doing})!);
    expect(line({'kind': 'tool', 'tool': 'Read', 'detail': 'collar.log'}), 'Reads collar.log');
    expect(line({'kind': 'tool', 'tool': 'mcp__shop__stock_low'}), 'Uses shop');
    expect(workLine(const Work()), 'Works');
    lang = Lang.th;
    expect(line({'kind': 'tool', 'tool': 'Read', 'detail': 'collar.log'}), 'กำลังอ่าน collar.log');
    expect(line({'kind': 'think'}), 'กำลังคิด');
  });
}
