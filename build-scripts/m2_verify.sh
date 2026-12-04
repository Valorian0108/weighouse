#!/usr/bin/env bash
echo "=== WriteString on Builder? ==="
grep -rn "func (b \*Builder) WriteString" "$HOME/gno-src/gnovm/stdlibs/strings/builder.gno"
echo "=== example usage of WriteString in a realm ==="
grep -rn "WriteString" "$HOME/gno-src/examples/gno.land/r/nt/commondao/v0/proposal_council.gno" | head -3

# workspace root so gnodev/gno test resolve p/feedmath for r/oracle locally
W="/mnt/c/Users/USER/computing  logic/gfeed/gnowork.toml"
printf '' > "$W"
echo "=== created workspace marker (0 bytes, like examples/gnowork.toml) ==="
ls -la "/mnt/c/Users/USER/computing  logic/gfeed/gnowork.toml"

# module file for the oracle realm
cat > "/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/oracle/v0/gnomod.toml" <<'EOF'
module = "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"
gno = "0.9"
EOF
echo "=== gnomod.toml ==="
cat "/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/oracle/v0/gnomod.toml"
