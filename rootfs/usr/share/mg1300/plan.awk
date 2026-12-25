# The changes between two "uci show" listings (before, after), as LuCI's page stages them: for
# plan_diff in lib.sh. -v q="'": the quote uci puts around values.
function js(s) { gsub(/\\/, "\\\\&", s); gsub(/"/, "\\\"", s); gsub(/[\001-\037]/, "", s); return "\"" s "\"" }
function emit(x) { out = out (out == "" ? "" : ",") "[" x "]" }
# the values of one line: 'a' or 'a' 'b'; a quote inside is '\''
function values(v, list,    n, i) {
	if (substr(v, 1, 1) != q) { list[1] = v; return 1 }
	v = substr(v, 2, length(v) - 2)
	n = split(v, list, q " " q)
	for (i = 1; i <= n; i++) gsub(q "\\\\" q q, q, list[i])
	return n
}
# options that are lists, also with one value
function islist(k,    p, n) {
	n = split(k, p, ".")
	return p[3] ~ /^(addresses|dns|dns_search|allowed_ips|rebind_domain|vpn_domains)$/ || (p[1] == "firewall" && p[3] ~ /^(network|device)$/)
}
function value(k,    l, n, i, s) {
	n = split(k in is ? is[k] : was[k], l, "\n")
	if (!islist(k)) return js(l[1])
	for (i = 1; i <= n; i++) s = s (i > 1 ? "," : "") js(l[i])
	return "[" s "]"
}
{
	e = index($0, "="); if (!e) next
	k = substr($0, 1, e - 1); n = values(substr($0, e + 1), l)
	# "k in was" first: some awk create the element of an assignment before its right side
	for (i = 1; i <= n; i++)
		if (NR == FNR) { if (k in was) was[k] = was[k] "\n" l[i]; else was[k] = l[i] }
		else { if (k in is) is[k] = is[k] "\n" l[i]; else is[k] = l[i] }
	if (!(k in seen)) { seen[k] = 1; order[++keys] = k }
}
END {
	# new sections first, then their and the other options, then what goes
	for (i = 1; i <= keys; i++) {
		k = order[i]; if (split(k, p, ".") == 2 && (k in is) && !(k in was)) emit("\"add\"," js(p[1]) "," js(p[2]) "," js(is[k]))
	}
	for (i = 1; i <= keys; i++) {
		k = order[i]; if (split(k, p, ".") != 3) continue
		s = p[1] "." p[2]
		if (k in is) { if (!(k in was) || was[k] != is[k]) emit("\"set\"," js(p[1]) "," js(p[2]) "," js(p[3]) "," value(k)) }
		else if (s in is) emit("\"unset\"," js(p[1]) "," js(p[2]) "," js(p[3]))
	}
	for (i = 1; i <= keys; i++) {
		k = order[i]; if (split(k, p, ".") == 2 && (k in was) && !(k in is)) emit("\"remove\"," js(p[1]) "," js(p[2]))
	}
	printf "%s", out
}
