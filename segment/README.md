# Segment request planning

`plan` selects the zero-based half-open range containing a requested page.
It uses 10 pages when the requested size is nonpositive and checks every
previously held range against the named view. This matches the range
selection performed by the upstream segment handler.

This is a planning helper only: it does not validate a public key, filter
parts, authorize access, create or encrypt a BDF segment, or serve HTTP.
In particular, the selected range is not a protected document. Those steps
remain open in `issues/open/20261109-thumbnail-segment.md`.
