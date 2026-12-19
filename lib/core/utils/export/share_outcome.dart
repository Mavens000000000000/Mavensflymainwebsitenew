/// What one attempt to hand a file to the phone's share sheet did.
///
/// `needsTap` is the iPhone/iPad case behind the owner's "stuck at the
/// download button" (19 Dec): Safari only lets a page share, open or
/// save a file straight from a tap, and building the document first
/// uses that tap up, so the share is refused (NotAllowedError). A
/// fresh tap on the "file is ready" sheet then works.
enum ShareOutcome { shared, cancelled, unsupported, needsTap }
