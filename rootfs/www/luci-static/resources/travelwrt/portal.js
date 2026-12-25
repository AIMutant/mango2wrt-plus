'use strict';
'require baseclass';
'require rpc';

/*
 * Link to the login page of a hotel or train network (#85, #148). Opens any plain http:// page at
 * first, which such a network answers with its login page. The router meanwhile asks for the
 * address itself: some networks redirect to a name that resolves nowhere and hide the real
 * login page in the redirect; then the link goes there directly.
 */

const callPortal = rpc.declare({ nobatch: true, object: 'travelwrt-uplink', method: 'portal', expect: { '': {} } });
const ANY_PAGE = 'http://neverssl.com/';
const KEEP = 30000;

/* found: the address of the last answer, so that a redrawn link is the same at once */
let last = null, at = 0, found = null;

/* the address to open, or null when the router saw no login page */
function pick(p) {
	const http = u => /^https?:\/\//.test(u || '') ? u : null;
	if (!p || !p.portal) return null;
	return (p.resolves === false ? http(p.direct) : null) || http(p.url);
}

function ask() {
	if (!last || Date.now() - at > KEEP) {
		at = Date.now();
		last = L.resolveDefault(callPortal(), {}).then(p => (found = pick(p)));
	}
	return last;
}

return baseclass.extend({
	pick: pick,
	link() {
		const a = E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': found || ANY_PAGE, 'target': '_blank', 'rel': 'noreferrer' }, [_('Open the login page')]);
		ask().then(url => a.setAttribute('href', url || ANY_PAGE));
		return a;
	}
});
