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
## Statistics follow the company table (pipeline 08 §2, baseline 33): eligible
## players are counted automatically (EEA/UK by UMP), no pop-up; the Data Stats
## switch in settings withdraws at any time (applied by Analytics).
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

## Statistics for this player (before the settings switch): {"collect", "analytics",
## "ad_storage", "ad_user_data", "ad_personalization"}. Nothing for "none", while
## UMP has no answer (status 0), while a required consent is missing (status 2),
## or where GDPR applies and purpose 1 is not (or no longer) consented. Teens:
## analytics storage only. Adults under GDPR send the ad signals their TCF
## purposes allow (1 storage, 1+7 user data, 3+4 personalisation); elsewhere all.
static func statistics(m: String, status: Dictionary) -> Dictionary:
	var off := {"collect": false, "analytics": false, "ad_storage": false, "ad_user_data": false, "ad_personalization": false}
	if m == "none":
		return off
	var c := int(status.get("consent", 0))
	var gdpr := int(status.get("gdpr", -1))
	var p := String(status.get("purposes", ""))
	var has := func(i: int) -> bool: return p.length() >= i and p[i - 1] == "1"
	if c != 1 and c != 3:
		return off
	if gdpr == 1 and (c != 3 or not has.call(1)):
		return off
	if m == "teen":
		return {"collect": true, "analytics": true, "ad_storage": false, "ad_user_data": false, "ad_personalization": false}
	var out := {"collect": true, "analytics": true, "ad_storage": true, "ad_user_data": true, "ad_personalization": true}
	if gdpr == 1:
		out.ad_storage = has.call(1)
		out.ad_user_data = has.call(1) and has.call(7)
		out.ad_personalization = has.call(3) and has.call(4)
	return out
