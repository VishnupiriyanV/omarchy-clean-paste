.pragma library

// Tracking parameters that never change what a page shows.
var TRACKING = [
  "fbclid", "gclid", "gclsrc", "dclid", "msclkid", "yclid", "twclid", "ttclid",
  "igshid", "igsh", "mc_cid", "mc_eid", "_hsenc", "_hsmi", "mkt_tok", "vero_id",
  "oly_enc_id", "oly_anon_id", "ref_src", "ref_url", "s_cid", "spm", "scm",
  "wickedid", "rb_clickid", "_openstat", "si", "feature", "pp", "cmpid", "ncid"
]
var PREFIXES = ["utm_", "pk_", "mtm_", "hsa_", "cm_mmc", "stm_"]

// Pages that really need a parameter that looks like tracking.
var KEEP = {
  "youtube.com": ["feature"],
  "music.youtube.com": [],
  "amazon.com": []
}

function hostOf(url) {
  return url.hostname.replace(/^www\./, "").toLowerCase()
}

function isTracking(name, extra) {
  var n = name.toLowerCase()
  if (TRACKING.indexOf(n) >= 0 || extra.indexOf(n) >= 0) return true
  for (var i = 0; i < PREFIXES.length; i++) if (n.indexOf(PREFIXES[i]) === 0) return true
  return false
}

// Returns the cleaned URL, or null when the text is not a single http(s) link
// or nothing needed removing.
function cleanUrl(text, extra, allowDomains) {
  extra = (extra || []).map(function (s) { return String(s).trim().toLowerCase() }).filter(Boolean)
  allowDomains = (allowDomains || []).map(function (s) { return String(s).trim().toLowerCase() }).filter(Boolean)
  var s = String(text || "").trim()
  if (!/^https?:\/\/\S+$/i.test(s)) return null

  // The fragment starts at the first "#"; a "?" after it belongs to the fragment
  // (for example a client-side route), never to the query string.
  var hashIndex = s.indexOf("#")
  var beforeHash = hashIndex < 0 ? s : s.slice(0, hashIndex)
  var hash = hashIndex < 0 ? "" : s.slice(hashIndex)
  var qIndex = beforeHash.indexOf("?")
  if (qIndex < 0) return null
  var base = beforeHash.slice(0, qIndex)
  var query = beforeHash.slice(qIndex + 1)

  var host = base.replace(/^https?:\/\//i, "").split("/")[0].split("@").pop().split(":")[0].replace(/^www\./, "").toLowerCase()
  for (var d = 0; d < allowDomains.length; d++) {
    if (host === allowDomains[d] || host.slice(-allowDomains[d].length - 1) === "." + allowDomains[d]) return null
  }
  var keep = KEEP[host] || []

  var kept = []
  var parts = query.split("&")
  for (var i = 0; i < parts.length; i++) {
    if (!parts[i]) continue
    var name = parts[i].split("=")[0]
    var decoded = name
    try { decoded = decodeURIComponent(name) } catch (e) {}
    if (keep.indexOf(decoded.toLowerCase()) < 0 && isTracking(decoded, extra)) continue
    kept.push(parts[i])
  }
  if (kept.length === parts.filter(Boolean).length) return null
  return base + (kept.length ? "?" + kept.join("&") : "") + hash
}
