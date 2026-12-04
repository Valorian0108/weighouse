#!/usr/bin/env bash
# M6 prereq receipt: security guide + threat taxonomy read from primary source.
set -u
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
SRC="$HOME/gno-src"
{
  echo "== M6 prereq: gno.land security guide + threat taxonomy READ =="
  date '+%F %T %z'
  cd "$SRC"
  echo "source tree: $(git describe --tags) commit $(git rev-parse --short HEAD)"
  echo
  sha256sum docs/resources/gno-security.md \
            docs/resources/gno-security-guide.md \
            examples/gno.land/r/docs/security_patterns/security_patterns.gno
  echo
  echo "Read in full this session:"
  echo "  - gno-security.md (55 lines): 5 threat classes 1a/1b/2/3/4 + defenses + sealing-is-not-a-boundary"
  echo "  - gno-security-guide.md (632 lines): threat model, 4 structural defenses, safety hypothesis A/B/C,"
  echo "    GRC20 encapsulation, anti-patterns 5.1-5.8, strengtheners 6.1/6.2, surprises 7.1-7.3,"
  echo "    10-item deploy checklist (section 8), worked counter example"
  echo "  - security_patterns realm (68 lines): assertAdmin(cur) + IsCurrent + Previous().Address + sanitized Render"
  echo "Key takeaways for The Waag audit:"
  echo "  * Class 2 (designation-forgery): never trust address params as caller identity"
  echo "  * Anti-pattern 5.1a: avl.Tree has exported mutators despite unexported fields - never return tree pointers"
  echo "  * Anti-pattern 5.2/(B): avl.Node.Iterate(cb) is a NAMED B-class laundering vector if tree reachable"
  echo "  * 5.7: realm values cannot be persisted (we store Address strings)"
  echo "  * Section 8 checklist = the M6 SECURITY.md skeleton"
  echo "PREREQ_READING_DONE"
} | tee "$RUNS/m6_prereq_security_reading.log"
