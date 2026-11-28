class_name Ads
extends Node
## Rewarded ads (the only ad format in HordeBurst). Placements:
##   revive           once per run: back at full health when the mage falls
##   double_crystals  on the results page: this run's crystals ×2
##   reroll           after the free rerolls are used: up to AD_REROLLS per run
## main.gd creates the one instance (Ads.inst); the game calls the static
## Ads.available() / Ads.can_show() / Ads.show_rewarded(), which answer "no" without it.
##
## Backends:
##   android  Google Mobile Ads + UMP through the bridge
##            android_bridge/.../HordeAds.java (built in by tools/android/build_android.ps1)
##   preview  debug builds on desktop (the Windows test build): a test-ad overlay
##            that grants the reward after PREVIEW_SECONDS, or none if skipped
##   none     anything else: no ad buttons anywhere
##
## Android start-up follows Google's order: UMP gathers consent (its form
## appears only where the law requires it), its answer goes to Analytics
## (consent mode), and only when ads may be requested is the SDK started and one
## rewarded ad loaded ahead; a failed load is retried after RETRY seconds and a
## new ad is loaded after each showing. Ad unit: data/ads.json "rewarded"
## (written by the store build only); empty means Google's test unit.

signal changed                   # can_show() or the privacy-options requirement may have changed

const BRIDGE := "HordeAds"
const CONFIG := "res://data/ads.json"
const TEST_REWARDED := "ca-app-pub-3940256099942544/5224354917"
const RETRY := 30.0
const PREVIEW_SECONDS := 1.5
const AD_REROLLS := 3

static var inst: Ads = null

var mode := "none"
var bridge: Object = null
var unit := TEST_REWARDED
var sdk_ready := false
var loading := false
var loaded := false
var privacy_required := false
var retry_t := -1.0
var showing := {}                # {n, placement, done, earned}
var shows := 0
## preview_auto: tests settle a preview ad on the next frame with this result, no overlay.
var preview_auto := false
var preview_result := true
var _overlay: CanvasLayer = null

## Creates the instance under `parent`. force_mode "" picks by platform.
static func setup(parent: Node, force_mode := "") -> Ads:
	var a := Ads.new()
	a.name = "Ads"
	a.mode = force_mode if force_mode != "" else _pick_mode()
	inst = a
	parent.add_child(a)
	return a

static func _pick_mode() -> String:
	if Engine.has_singleton(BRIDGE):
		return "android"
	if OS.is_debug_build() and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return "preview"
	return "none"

func _ready() -> void:
	if mode != "android":
		return
	bridge = Engine.get_singleton(BRIDGE)
	if bridge == null:
		mode = "none"
		return
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(CONFIG)) if FileAccess.file_exists(CONFIG) else null
	if cfg is Dictionary and String(cfg.get("rewarded", "")) != "":
		unit = String(cfg.rewarded)
	bridge.connect("ump_done", _on_ump_done)
	bridge.connect("privacy_form_closed", _on_privacy_closed)
	bridge.connect("ads_ready", _on_ads_ready)
	bridge.connect("rewarded_loaded", _on_loaded)
	bridge.connect("rewarded_failed", _on_failed)
	bridge.connect("rewarded_event", _on_event)
	bridge.connect("ad_paid", _on_paid)
	var debug_geo := 0
	var debug_hash := ""
	if cfg is Dictionary and OS.has_feature("qa"):
		debug_geo = int(cfg.get("qa_debug_geography", 0))
		debug_hash = String(cfg.get("qa_test_device", ""))
	bridge.umpGather(debug_geo, debug_hash)

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _process(delta: float) -> void:
	if retry_t > 0.0:
		retry_t -= delta
		if retry_t <= 0.0:
			retry_t = -1.0
			_load()

# ------------------------------------------------------------------ public

## Ads can appear in this build (show the placement's button, maybe disabled while loading).
static func available() -> bool:
	return inst != null and inst.mode != "none" and (inst.mode == "preview" or inst.sdk_ready)

## An ad can be shown right now.
static func can_show() -> bool:
	if inst == null or not inst.showing.is_empty():
		return false
	return inst.mode == "preview" or (inst.mode == "android" and inst.loaded)

## Shows a rewarded ad; done(earned: bool) is called once it closes.
## Returns false (done is not called) when no ad can be shown now.
static func show_rewarded(placement: String, done: Callable) -> bool:
	if not can_show():
		return false
	inst._show(placement, done)
	return true

## The placement's button was put in front of the player.
static func offered(placement: String) -> void:
	if available():
		Analytics.event("ad_offer", {"placement": placement})

## UMP says this player must be able to reopen the consent choices (settings button).
static func privacy_options_required() -> bool:
	return inst != null and inst.privacy_required

static func show_privacy_options() -> void:
	if inst != null and inst.mode == "android":
		inst.bridge.umpShowPrivacyOptions()

# ------------------------------------------------------------------ consent and loading

func _on_ump_done(result: String) -> void:
	var st = JSON.parse_string(String(bridge.umpStatus()))
	var status: Dictionary = st if st is Dictionary else {}
	privacy_required = int(status.get("privacy", 0)) == 2
	if Analytics.inst != null:
		Analytics.inst.apply_consent(status)
	if result != "ok":
		print("Ads: UMP ", result)
	if bool(status.get("can_request", false)):
		bridge.adsInitialize()
	changed.emit()

func _on_privacy_closed(_result: String) -> void:
	_on_ump_done("ok")

func _on_ads_ready(result: String) -> void:
	if result != "ok":
		print("Ads: start ", result)
		return
	sdk_ready = true
	_load()
	changed.emit()

func _load() -> void:
	if mode != "android" or not sdk_ready or loading or loaded or not showing.is_empty():
		return
	loading = true
	bridge.rewardedLoad(unit)

func _on_loaded(_r: String) -> void:
	loading = false
	loaded = true
	changed.emit()

func _on_failed(code: String) -> void:
	loading = false
	loaded = false
	retry_t = RETRY
	print("Ads: load failed ", code)

# ------------------------------------------------------------------ showing

func _show(placement: String, done: Callable) -> void:
	shows += 1
	showing = {"n": shows, "placement": placement, "done": done, "earned": false}
	Analytics.event("ad_show", {"placement": placement})
	changed.emit()
	match mode:
		"android":
			loaded = false
			showing.n = int(bridge.rewardedShow())
		"preview":
			if preview_auto:
				_settle_later.call_deferred(showing.n, preview_result)
			else:
				_preview_overlay(showing.n)

func _on_event(ev: String) -> void:
	var parts := ev.split(" ")
	if parts.size() < 2 or showing.is_empty() or int(parts[0]) != int(showing.n):
		return
	match parts[1]:
		"earned":
			showing.earned = true
		"closed":
			_finish("")
		"show_failed":
			_finish(parts[2] if parts.size() > 2 else "?")

func _settle_later(n: int, earned: bool) -> void:
	if showing.is_empty() or int(showing.n) != n:
		return
	showing.earned = earned
	_finish("")

func _finish(fail: String) -> void:
	var s := showing
	showing = {}
	if fail != "":
		Analytics.event("ad_fail", {"placement": s.placement, "reason": fail})
	elif s.earned:
		Analytics.event("ad_reward", {"placement": s.placement})
	_load()
	changed.emit()
	var cb: Callable = s.done
	cb.call(bool(s.earned) and fail == "")

func _on_paid(v: String) -> void:
	var p := v.split(" ")
	if p.size() < 2:
		return
	Analytics.event("ad_impression", {"ad_platform": "google_admob", "ad_source": "admob", "ad_format": "rewarded",
		"ad_unit_name": unit, "value": float(p[0]) / 1000000.0, "currency": p[1]})

## Desktop preview: a plain test-ad screen (never shipped: debug builds only, English only).
func _preview_overlay(n: int) -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 100
	add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	bg.add_child(box)
	var lab := UIKit.label("TEST AD · desktop preview\n%s" % showing.placement, 34)
	box.add_child(lab)
	var claim := UIKit.button("Reward in %.1f s" % PREVIEW_SECONDS, 28, UIKit.EDGE, Vector2(420, 64))
	claim.disabled = true
	box.add_child(claim)
	var skip := UIKit.button("Close without reward", 24, UIKit.EDGE, Vector2(420, 56))
	box.add_child(skip)
	box.position -= box.get_combined_minimum_size() / 2.0
	var close := func(earned: bool):
		if is_instance_valid(_overlay):
			_overlay.queue_free()
		_overlay = null
		_settle_later(n, earned)
	claim.pressed.connect(close.bind(true))
	skip.pressed.connect(close.bind(false))
	get_tree().create_timer(PREVIEW_SECONDS).timeout.connect(func():
		if is_instance_valid(claim):
			claim.disabled = false
			claim.text = "Claim reward")
