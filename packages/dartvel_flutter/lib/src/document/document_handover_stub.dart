/// No browser, no server-rendered document: a native application is Flutter
/// from its first frame.
library;

/// Nothing to hand over.
void dvDocumentHandoverInstall() {}

/// There never was a document.
bool get dvDocumentHandedOver => true;

/// No capture without a browser.
void dvDocumentCaptureInstall() {}
