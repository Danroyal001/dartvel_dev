# Request-time data for ordinary pages

Normal pages can export a typed route-resolver map from
`lib/backend/page_data/index.dart`. The backend generator imports this
Flutter-free library and composes it before generated model-page resolution:

```dart
final dartvelRoutePageData = <String, DVPageDataResolver>{
  '/orders/:id': (request) async => DVPageData(
    title: 'Order ${request.params['id']}',
    document: [
      const DVDocumentBlock.heading('Order'),
      DVDocumentBlock.link('Invoice', '/invoices/${request.params['id']}'),
    ],
  ),
};
```

A matched hook owns that route, including a null result. An unmatched route
falls back to the existing model resolver. Path parameters and request
headers are passed to the hook. Existing await/cache/SWR/defer page-data
settings retain their behavior. Use await for frequently changing or private
content, and scope shared caches appropriately. The hook must authorize
request data before reading private rows; declaring it is not authentication.

`DVPageData.document` contains typed headings, paragraphs and links; core
escapes text and attributes and refuses dangerous link schemes. Documents
round-trip through the page cache. The same rendering function serves
preview and the web-server backend; no app-owned HTML render path is added.
An application should build its Flutter tree and these semantic blocks from
the same typed data, rather than duplicating business logic.

`DV.FileStorage.root('data')` binds storage to a single literal named local
root on server and Flutter targets with a filesystem. Module analysis records
`filesystem: data`; computed root names are unresolved and refused until
reviewed. Keys may be computed within that root; lexical path traversal is
rejected by the existing local adapter. This API does not claim OS sandboxing
or symlink-safe confinement. Host root contents and symlinks remain trusted.

Generated importCsv now reads logical RFC 4180 records, including quoted
newlines and escaped quotes. `dvEncodeCsv` quotes string cells, leaving null
cells unquoted and empty; `dvDecodeCsv` therefore distinguishes null from an
empty quoted string. Unterminated/invalid quoted records throw instead of
silently importing truncated values. Legacy unquoted empty cells represent
null; quote an intentional empty string. NDJSON behavior is unchanged.

A directory guard that unconditionally returns null still runs in the client,
but does not mark the page as requiring a Dartvel server session. Real guards,
auth middleware and policy/MFA requirements retain the existing server gate.
This permits pages protected by an external boundary such as nginx basic auth
without inventing a Dartvel sign-in screen. Bind the backend to loopback and
keep that external boundary in place; the neutral guard is not authentication.
