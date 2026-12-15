// MIDI messages: the bytes a controller sends, read into messages, and the
// messages the app sends, written back to bytes. No device is involved: a
// pad's bytes arrive in chunks of any size, so the reader's rules (running
// status, real-time messages inside others, System Exclusive) are the part
// worth pinning.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('writing', () {
    test('a note on is 0x9n, the note, the velocity', () {
      expect(DVMidiNoteOn(channel: 0, note: 60, velocity: 100).toBytes(), <int>[0x90, 60, 100]);
      expect(DVMidiNoteOn(channel: 15, note: 127, velocity: 1).toBytes(), <int>[0x9f, 127, 1]);
    });

    test('a note off, a controller, a program and a pitch bend', () {
      expect(DVMidiNoteOff(channel: 2, note: 36, velocity: 0).toBytes(), <int>[0x82, 36, 0]);
      expect(DVMidiControlChange(channel: 1, controller: 7, value: 99).toBytes(), <int>[0xb1, 7, 99]);
      expect(DVMidiProgramChange(channel: 0, program: 5).toBytes(), <int>[0xc0, 5]);
      // 14 bits, least significant first: 8192 is the centre.
      expect(DVMidiPitchBend(channel: 0, value: 8192).toBytes(), <int>[0xe0, 0x00, 0x40]);
      expect(DVMidiPitchBend(channel: 0, value: 16383).toBytes(), <int>[0xe0, 0x7f, 0x7f]);
    });

    test('System Exclusive is framed with F0 and F7', () {
      expect(DVMidiSystemExclusive(<int>[0x7e, 0x7f, 0x06, 0x01]).toBytes(), <int>[0xf0, 0x7e, 0x7f, 0x06, 0x01, 0xf7]);
    });

    test('a value outside 0 to 127, or a channel outside 0 to 15, is refused rather than sent as another message', () {
      expect(() => DVMidiNoteOn(channel: 0, note: 128, velocity: 1), throwsArgumentError);
      expect(() => DVMidiNoteOn(channel: 16, note: 1, velocity: 1), throwsArgumentError);
      expect(() => DVMidiPitchBend(channel: 0, value: 16384), throwsArgumentError);
      expect(() => DVMidiSystemExclusive(<int>[0x80]), throwsArgumentError);
    });
  });

  group('reading', () {
    late DVMidiParser parser;
    setUp(() => parser = DVMidiParser());

    test('reads each kind of channel message', () {
      final List<DVMidiMessage> read = parser.add(<int>[
        0x90, 60, 100, //
        0x80, 60, 64,
        0xb0, 7, 127,
        0xc2, 9,
        0xe1, 0x00, 0x40,
        0xd0, 50,
        0xa0, 60, 30,
      ]);
      expect(read, <DVMidiMessage>[
        DVMidiNoteOn(channel: 0, note: 60, velocity: 100),
        DVMidiNoteOff(channel: 0, note: 60, velocity: 64),
        DVMidiControlChange(channel: 0, controller: 7, value: 127),
        DVMidiProgramChange(channel: 2, program: 9),
        DVMidiPitchBend(channel: 1, value: 8192),
        DVMidiChannelPressure(channel: 0, pressure: 50),
        DVMidiPolyPressure(channel: 0, note: 60, pressure: 30),
      ]);
    });

    test('a note on with velocity 0 is a note off, as controllers send it', () {
      expect(parser.add(<int>[0x91, 40, 0]), <DVMidiMessage>[DVMidiNoteOff(channel: 1, note: 40, velocity: 0)]);
    });

    test('running status: a status byte once, then data for the same message again', () {
      final List<DVMidiMessage> read = parser.add(<int>[0x90, 60, 100, 62, 90, 64, 80]);
      expect(read.map((DVMidiMessage m) => (m as DVMidiNoteOn).note), <int>[60, 62, 64]);
    });

    test('bytes arrive in any chunks, and a message split across them is read once', () {
      final List<DVMidiMessage> all = <DVMidiMessage>[
        ...parser.add(<int>[0x90]),
        ...parser.add(<int>[60]),
        ...parser.add(<int>[100, 0xb0]),
        ...parser.add(<int>[7, 64]),
      ];
      expect(all, <DVMidiMessage>[
        DVMidiNoteOn(channel: 0, note: 60, velocity: 100),
        DVMidiControlChange(channel: 0, controller: 7, value: 64),
      ]);
    });

    test('a real-time message inside another does not break it, and is a message of its own', () {
      final List<DVMidiMessage> read = parser.add(<int>[0x90, 60, 0xf8, 100]);
      expect(read, <DVMidiMessage>[
        DVMidiRealtime(0xf8),
        DVMidiNoteOn(channel: 0, note: 60, velocity: 100),
      ]);
    });

    test('System Exclusive is read whole, and real-time inside it is passed on', () {
      final List<DVMidiMessage> read = parser.add(<int>[0xf0, 1, 2, 0xf8, 3, 0xf7, 0x90, 1, 1]);
      expect(read.first, DVMidiRealtime(0xf8));
      expect((read[1] as DVMidiSystemExclusive).data, <int>[1, 2, 3]);
      expect(read[2], isA<DVMidiNoteOn>());
    });

    test('a data byte with no status, and a status that interrupts an unfinished message, are dropped, never misread', () {
      expect(parser.add(<int>[0x40, 0x41]), isEmpty);
      // The note on is cut off by a controller; only the controller is read.
      expect(parser.add(<int>[0x90, 60, 0xb0, 7, 1]), <DVMidiMessage>[
        DVMidiControlChange(channel: 0, controller: 7, value: 1),
      ]);
    });

    test('write then read gives back what was written, for every channel and note', () {
      for (int channel = 0; channel < 16; channel++) {
        for (final int note in <int>[0, 1, 63, 64, 127]) {
          final DVMidiNoteOn message = DVMidiNoteOn(channel: channel, note: note, velocity: 99);
          expect(DVMidiParser().add(message.toBytes()), <DVMidiMessage>[message]);
        }
      }
    });
  });

  test('messages are equal when they say the same thing, and print as a person would say it', () {
    expect(DVMidiNoteOn(channel: 0, note: 60, velocity: 100), DVMidiNoteOn(channel: 0, note: 60, velocity: 100));
    expect(DVMidiNoteOn(channel: 0, note: 60, velocity: 100).toString(), 'note on C4 (60) velocity 100, channel 1');
    expect(DVMidiControlChange(channel: 3, controller: 7, value: 5).toString(), 'controller 7 = 5, channel 4');
  });

  group('the registered backend', () {
    tearDown(() => DVMidi.registerBackend(null));

    test('says plainly that there is none, rather than listing nothing', () async {
      DVMidi.registerBackend(null);
      expect(DVMidi.isAvailable, isFalse);
      await expectLater(DVMidi.ports(), throwsA(isA<DVMidiUnavailable>()));
    });

    test('lists ports and opens them through whatever backend the platform registered', () async {
      final DVFakeMidiBackend fake = DVFakeMidiBackend()..addPort('Pad', input: true, output: true);
      DVMidi.registerBackend(fake);
      expect(DVMidi.isAvailable, isTrue);
      final List<DVMidiPort> ports = await DVMidi.ports();
      expect(ports.single.name, 'Pad');
      final DVMidiInput input = await DVMidi.openInput(ports.single);
      final List<DVMidiMessage> got = <DVMidiMessage>[];
      input.messages.listen(got.add);
      fake.deliver('Pad', DVMidiNoteOn(channel: 0, note: 36, velocity: 127));
      await Future<void>.delayed(Duration.zero);
      expect(got.single, DVMidiNoteOn(channel: 0, note: 36, velocity: 127));
      final DVMidiOutput output = await DVMidi.openOutput(ports.single);
      await output.send(DVMidiNoteOn(channel: 0, note: 36, velocity: 1));
      expect(fake.sent('Pad').single, DVMidiNoteOn(channel: 0, note: 36, velocity: 1));
    });
  });
}
