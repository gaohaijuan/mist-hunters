class_name Eligibility
extends RefCounted
## Who may see ads and be counted in statistics (studio rule, shared with
## Candy House and Block Spree; game-studio-pipeline 07 §2–3, 08 §2), from the
## age answer and, for teens, the region rules in data/teen_rules.json (one row
## per region group and age band, each with its basis; closed unless the row
## says otherwise):
## - 18 or older: the adult path (UMP consent, then ads and statistics).
## - 13–15 or 16–17: restricted ads (CHILD treatment, G cap) only where the SIM
##   country and the current network country agree on one region whose row opens
##   that whole band (first release: UK only); no SIM, two SIMs, a missing or
##   conflicting country, or roaming: neither. Statistics for covered teens send
##   analytics storage only, never an ad signal.
## - 12 or under, "prefer not to say", not answered: no ads, no statistics.
## Statistics: see statistics() below; the Data Stats switch in settings
## withdraws at any time (applied by Analytics).
## The countries are read on the device, never stored or sent. Language, time
## zone and billing country are never used.

const RULES := "res://data/teen_rules.json"
const BANDS := ["under_13", "13_15", "16_17", "18_plus", "unknown"]
const TEEN_BANDS := ["13_15", "16_17"]

static func load_rules() -> Dictionary:
	if not FileAccess.file_exists(RULES):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(RULES))
	return parsed if parsed is Dictionary else {}

## The one country the SIM and the network agree on, or "" with the reason.
static func region(signals: Dictionary) -> Dictionary:
	if signals.is_empty() or signals.has("error"):
		return {"country": "", "why": "no_signal"}
	if int(signals.get("sims", 0)) > 1:
		return {"country": "", "why": "multi_sim"}
	var sim := String(signals.get("sim", ""))
	var network := String(signals.get("network", ""))
	if sim.is_empty() or network.is_empty():
		return {"country": "", "why": "missing"}
	if sim != network or bool(signals.get("roaming", false)):
		return {"country": "", "why": "conflict"}
	return {"country": sim, "why": "sim_network"}

## "adult", "teen" or "none" (ads and statistics follow the same answer).
static func mode(band: String, country: String, rules: Dictionary) -> String:
	if band == "18_plus":
		return "adult"
	if band in TEEN_BANDS and teen_open(band, country, rules):
		return "teen"
	return "none"

## Whether the region's row opens this whole age band.
static func teen_open(band: String, country: String, rules: Dictionary) -> bool:
	if country.is_empty() or not band in TEEN_BANDS:
		return false
	for row in rules.get("rows", []):
		if row is Dictionary and country in row.get("countries", []):
			return bool(row.get(band, false))
	return false

## Ad request settings: adults get no age treatment and the T cap; a covered
## teen gets the row's treatment and cap (CHILD and G unless stricter), and UMP
## is told the player is under the age of consent only where the row says so.
static func ad_config(m: String, band: String, country: String, rules: Dictionary) -> Dictionary:
	if m == "adult":
		return {"treatment": "", "max_rating": "T", "under_age": false}
	for row in rules.get("rows", []):
		if row is Dictionary and country in row.get("countries", []):
			return {"treatment": String(row.get("treatment", "child")), "max_rating": String(row.get("max_rating", "G")),
				"under_age": bool(row.get("under_age_of_consent", {}).get(band, true))}
	return {"treatment": "child", "max_rating": "G", "under_age": true}

## Ads may be requested: UMP allows it and, where GDPR applies, TCF purpose 1
## (store or access information on a device) was consented to.
static func ads_allowed(status: Dictionary) -> bool:
	if not bool(status.get("can_request", false)):
		return false
	return int(status.get("gdpr", -1)) != 1 or String(status.get("purposes", "")).begins_with("1")

## Consent codes for Firebase consent mode: grant, deny, or leave as UMP wrote it.
const GRANT := 1
const DENY := 0
const UMP := -1

## Statistics for this player (before the settings switch), user decision
## 2026-11-29 (pipeline 08 §2, 11 §4, baseline 33):
## {"collect": bool, "analytics", "ad_storage", "ad_user_data", "ad_personalization": GRANT/DENY/UMP}.
## - "none" (not answered, 12 or under, prefer not to say, teens outside open
##   regions): nothing.
## - Nothing while UMP has no answer (status 0) or a required consent is missing
##   (status 2).
## - EEA / UK / Switzerland (GDPR applies): no extra pop-up and the code never
##   grants analytics storage there — UMP writes the four types to Firebase
##   (consent mode switched on in AdMob), so they are left as UMP set them.
##   Collection runs only while TCF purpose 1 is consented, so declining or
##   withdrawing means no events at all. Teens: ad signals still denied.
## - Elsewhere: counted automatically, no pop-up; adults grant all four types,
##   teens (open regions) analytics storage only.
static func statistics(m: String, status: Dictionary) -> Dictionary:
	var off := {"collect": false, "analytics": DENY, "ad_storage": DENY, "ad_user_data": DENY, "ad_personalization": DENY}
	if m == "none":
		return off
	var c := int(status.get("consent", 0))
	var gdpr := int(status.get("gdpr", -1))
	if c != 1 and c != 3:
		return off
	if gdpr == 1:
		if c != 3 or not String(status.get("purposes", "")).begins_with("1"):
			return off
		if m == "teen":
			return {"collect": true, "analytics": UMP, "ad_storage": DENY, "ad_user_data": DENY, "ad_personalization": DENY}
		return {"collect": true, "analytics": UMP, "ad_storage": UMP, "ad_user_data": UMP, "ad_personalization": UMP}
	if m == "teen":
		return {"collect": true, "analytics": GRANT, "ad_storage": DENY, "ad_user_data": DENY, "ad_personalization": DENY}
	return {"collect": true, "analytics": GRANT, "ad_storage": GRANT, "ad_user_data": GRANT, "ad_personalization": GRANT}
