// MIDI on Linux, through the ALSA sequencer. No controller is needed: the
// sequencer lets one process make virtual ports and connect to them, so a
// message sent on one is received on the other through the real kernel
// sequencer, exactly the path a USB controller's notes take.
@TestOn('linux')
library;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/src/platform/linux/linux_midi_alsa.dart';
import 'package:flutter_test/flutter_test.dart';

Future<T> next<T>(Stream<T> stream) => stream.first.timeout(const Duration(seconds: 5));

void main() {
  final String? skip = !DVAlsaMidiBackend.isInstalled ? 'libasound is not installed' : DVAlsaMidiBackend.sequencerProblem();

  late DVAlsaMidiBackend backend;
  setUp(() => backend = DVAlsaMidiBackend());
  tearDown(() => backend.dispose());

  test('a note sent on a virtual output arrives at an input opened on it', () async {
    final DVMidiOutput source = await backend.createVirtualOutput('dv-test-source');
    final DVMidiPort port = (await backend.ports()).firstWhere((DVMidiPort p) => p.name == 'dv-test-source');
    expect(port.isInput, isTrue, reason: 'something others can read from');
    final DVMidiInput input = await backend.openInput(port);
    final Future<DVMidiMessage> got = next(input.messages);
    await source.send(DVMidiNoteOn(channel: 3, note: 60, velocity: 101));
    expect(await got, DVMidiNoteOn(channel: 3, note: 60, velocity: 101));
    await input.close();
    await source.close();
  }, skip: skip);

  test('a message sent to a port arrives at the virtual input that made it', () async {
    final DVMidiInput sink = await backend.createVirtualInput('dv-test-sink');
    final DVMidiPort port = (await backend.ports()).firstWhere((DVMidiPort p) => p.name == 'dv-test-sink');
    expect(port.isOutput, isTrue, reason: 'something others can write to');
    final DVMidiOutput output = await backend.openOutput(port);
    final Future<DVMidiMessage> got = next(sink.messages);
    await output.send(DVMidiControlChange(channel: 0, controller: 21, value: 127));
    expect(await got, DVMidiControlChange(channel: 0, controller: 21, value: 127));
    await output.close();
    await sink.close();
  }, skip: skip);

  test('every kind of message crosses the sequencer unchanged, System Exclusive included', () async {
    final DVMidiInput sink = await backend.createVirtualInput('dv-test-all');
    final DVMidiOutput output = await backend.openOutput((await backend.ports()).firstWhere((DVMidiPort p) => p.name == 'dv-test-all'));
    final List<DVMidiMessage> sent = <DVMidiMessage>[
      DVMidiNoteOn(channel: 0, note: 36, velocity: 127),
      DVMidiNoteOff(channel: 0, note: 36, velocity: 0),
      DVMidiControlChange(channel: 9, controller: 1, value: 64),
      DVMidiProgramChange(channel: 4, program: 12),
      DVMidiPitchBend(channel: 1, value: 12000),
      DVMidiChannelPressure(channel: 2, pressure: 33),
      DVMidiPolyPressure(channel: 2, note: 50, pressure: 33),
      DVMidiSystemExclusive(<int>[0x7e, 0x7f, 0x06, 0x01]),
    ];
    final List<DVMidiMessage> got = <DVMidiMessage>[];
    final StreamSubscription<DVMidiMessage> listening = sink.messages.listen(got.add);
    for (final DVMidiMessage message in sent) {
      await output.send(message);
    }
    final DateTime end = DateTime.now().add(const Duration(seconds: 5));
    while (got.length < sent.length && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(got, sent);
    await listening.cancel();
    await output.close();
    await sink.close();
  }, skip: skip);

  test('a virtual port is gone from the list once it is closed', () async {
    final DVMidiOutput source = await backend.createVirtualOutput('dv-test-gone');
    expect((await backend.ports()).any((DVMidiPort p) => p.name == 'dv-test-gone'), isTrue);
    await source.close();
    expect((await backend.ports()).any((DVMidiPort p) => p.name == 'dv-test-gone'), isFalse);
  }, skip: skip);

  test('the ports this backend opened itself are not offered back as a controller to pick', () async {
    final DVMidiInput sink = await backend.createVirtualInput('dv-test-mine');
    final List<DVMidiPort> ports = await backend.ports();
    final DVMidiPort mine = ports.firstWhere((DVMidiPort p) => p.name == 'dv-test-mine');
    expect(mine.isOwn, isTrue);
    await sink.close();
  }, skip: skip);

  test('without libasound or a sequencer, registering says so and registers nothing', () {
    if (skip == null) return;
    expect(DVAlsaMidiBackend.tryRegister(), isFalse);
  });
}
