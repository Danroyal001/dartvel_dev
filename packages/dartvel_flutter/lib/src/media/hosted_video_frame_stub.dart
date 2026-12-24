/// Off the web there is no frame to embed a site's player in: the press opens
/// the video's own page instead.
library;

import 'package:flutter/widgets.dart';

const bool dvCanEmbedHostedVideo = false;

Widget dvHostedVideoFrame(Uri embedUrl, String title) => const SizedBox.shrink();
