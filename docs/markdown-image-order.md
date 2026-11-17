# Markdown figure ordering

Markdown export can interleave **closed, standalone root figures** with surrounding root text blocks. An eligible figure has no nested structure or text runs. Empty figures do not consume an image; multiple images keep command order, and repeated image resources retain distinct placements while sharing their file and image count.

## Compatible provenance API

`render.extract_text_with_figure_origins(object, resolve, matrix?)` returns `(TextContent, Array[FigureOrigin])`. Each entry contains the existing structure-node index and a path consisting of Use/UseAt command indices followed by the processed Mark10 command index. Repeated calls to one object therefore have distinct paths. Paths are local to a single extraction/layer, not persistent document IDs or resource hashes.

The existing extraction functions, TextContent and TextNode fields are unchanged. Legacy entry points pass no sidecar; root path creation, child path copies, and mark path copies are all inside optional-sidecar branches. They allocate no additional path arrays. The same text collector applies masks, ActualText and existing depth/reuse limits. Suppressed marks produce no origin entry. A sidecar describes existing extraction behavior; it does not change how a child's unclosed structural state affects its caller.

The Markdown collector uses exact, unique path matches and requires both its own closed root scope and a standalone root node from text extraction. It never guesses correspondence from coordinates, figure-array position, text-run ordinal, or image hash. Running-text filtering keeps node indices stable. Images are still encoded/deduplicated in their original collection order before their Markdown blocks are placed.

## Deliberate fallbacks

Unmarked images, nested/mixed figures, list/table/paragraph images, unclosed figures, masked images, and missing or ambiguous origin matches retain the previous image-at-end behavior. A nonempty text layer whose structured blocks are empty retains the previous text-guessing behavior as well.

Any Mark4 (ActualText) in a traversed object disables image reordering for the **whole layer**, including otherwise unrelated figures. This conservative rule covers empty replacements, skipped child calls and pending ActualText that escapes a child and affects a later sibling. Existing image output and alternative text are not removed. Masked Mark4 can also trigger this conservative fallback.

This is not full mixed text/image ordering, does not change sheet export or Markdown-to-BDF conversion, and does not claim complete upstream fixture parity. `none`, `embed`, and file (`zip`) modes, empty-alt `image` fallback, missing-resource warnings and hash deduplication are retained.
