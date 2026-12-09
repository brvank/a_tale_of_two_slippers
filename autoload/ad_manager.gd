extends Node
## Manages Google Mobile Ads (AdMob) initialization, UMP consent, and Rewarded Ads
## for reviving lives ("rewarded_lives_3" -> 3 Live).

signal ad_state_changed
signal reward_granted(amount: int, item_name: String)
signal ad_failed(reason: String)
signal ad_closed

const APP_ID := "ca-app-pub-8757366923362108~8628351820"
const REWARDED_AD_UNIT_NAME := "rewarded_lives_3"
const REWARDED_AD_UNIT_ID := "ca-app-pub-8757366923362108/9065008085"
const REWARD_AMOUNT := 3
const REWARD_NAME := "Live"

var is_initialized: bool = false
var is_loading: bool = false
var is_showing: bool = false
var last_error: String = ""

var _rewarded_ad: RewardedAd = null
var _show_when_loaded: bool = false
var _init_started: bool = false

var _init_listener := OnInitializationCompleteListener.new()
var _load_callback := RewardedAdLoadCallback.new()
var _content_callback := FullScreenContentCallback.new()
var _reward_listener := OnUserEarnedRewardListener.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_configure_callbacks()
	if is_sdk_supported():
		_start_sdk_setup()


func is_sdk_supported() -> bool:
	return OS.get_name() == "Android" or OS.get_name() == "iOS" or OS.has_feature("editor")


func is_ad_ready() -> bool:
	return _rewarded_ad != null and not is_showing


func cancel_pending_show() -> void:
	_show_when_loaded = false


func get_status_label() -> String:
	if not is_sdk_supported():
		return "Rewarded ads are available on Android"
	if is_showing:
		return "Playing rewarded ad..."
	if is_ad_ready():
		return "Ad Ready! Watch for +3 Lives"
	if is_loading or not is_initialized:
		return "Loading rewarded ad..."
	if not last_error.is_empty():
		return "Ad unavailable — tap to retry"
	return "Tap to load rewarded ad"


func show_rewarded_ad() -> bool:
	if not is_sdk_supported():
		ad_failed.emit("Rewarded ads require Android/mobile device.")
		return false
	if is_showing:
		return false

	last_error = ""
	if _rewarded_ad != null:
		is_showing = true
		_show_when_loaded = false
		MusicPlayer.set_ad_paused(true)
		_rewarded_ad.show(_reward_listener)
		ad_state_changed.emit()
		return true

	_show_when_loaded = true
	if not is_initialized:
		_start_sdk_setup()
	elif not is_loading:
		load_rewarded_ad()
	ad_state_changed.emit()
	return true


func load_rewarded_ad() -> void:
	if not is_sdk_supported() or not is_initialized or is_loading or _rewarded_ad != null:
		return
	is_loading = true
	last_error = ""
	ad_state_changed.emit()
	var loader := RewardedAdLoader.new()
	loader.load(REWARDED_AD_UNIT_ID, AdRequest.new(), _load_callback)


func _configure_callbacks() -> void:
	_init_listener.on_initialization_complete = _on_initialization_complete

	_load_callback.on_ad_loaded = _on_ad_loaded
	_load_callback.on_ad_failed_to_load = _on_ad_failed_to_load

	_content_callback.on_ad_showed_full_screen_content = _on_ad_showed
	_content_callback.on_ad_dismissed_full_screen_content = _on_ad_dismissed
	_content_callback.on_ad_failed_to_show_full_screen_content = _on_ad_failed_to_show

	_reward_listener.on_user_earned_reward = _on_user_earned_reward


func _start_sdk_setup() -> void:
	if _init_started:
		return
	_init_started = true

	if Engine.has_singleton("PoingGodotAdMobConsentInformation"):
		var params := ConsentRequestParameters.new()
		UserMessagingPlatform.consent_information.update(
			params,
			_on_consent_update_success,
			_on_consent_update_failure
		)
	else:
		_initialize_mobile_ads()


func _on_consent_update_success() -> void:
	if UserMessagingPlatform.consent_information.get_is_consent_form_available():
		UserMessagingPlatform.load_consent_form(
			_on_consent_form_loaded,
			_on_consent_form_load_failed
		)
	else:
		_initialize_mobile_ads()


func _on_consent_update_failure(_form_error: FormError) -> void:
	_initialize_mobile_ads()


func _on_consent_form_loaded(consent_form: ConsentForm) -> void:
	var status := UserMessagingPlatform.consent_information.get_consent_status()
	if status == ConsentInformation.ConsentStatus.REQUIRED:
		consent_form.show(_on_consent_form_dismissed)
	else:
		_initialize_mobile_ads()


func _on_consent_form_load_failed(_form_error: FormError) -> void:
	_initialize_mobile_ads()


func _on_consent_form_dismissed(_form_error: FormError) -> void:
	_initialize_mobile_ads()


func _initialize_mobile_ads() -> void:
	if is_initialized:
		return
	var request_config := RequestConfiguration.new()
	request_config.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_G
	MobileAds.set_request_configuration(request_config)
	MobileAds.initialize(_init_listener)


func _on_initialization_complete(_status: InitializationStatus) -> void:
	is_initialized = true
	ad_state_changed.emit()
	load_rewarded_ad()


func _on_ad_loaded(ad: RewardedAd) -> void:
	is_loading = false
	ad.full_screen_content_callback = _content_callback
	_rewarded_ad = ad
	ad_state_changed.emit()
	if _show_when_loaded:
		show_rewarded_ad()


func _on_ad_failed_to_load(error: LoadAdError) -> void:
	is_loading = false
	_show_when_loaded = false
	last_error = error.message if error and not error.message.is_empty() else "Failed to load ad"
	ad_failed.emit(last_error)
	ad_state_changed.emit()


func _on_ad_showed() -> void:
	is_showing = true
	MusicPlayer.set_ad_paused(true)
	ad_state_changed.emit()


func _on_ad_dismissed() -> void:
	_destroy_ad()
	is_showing = false
	MusicPlayer.set_ad_paused(false)
	ad_closed.emit()
	ad_state_changed.emit()
	load_rewarded_ad()


func _on_ad_failed_to_show(error: AdError) -> void:
	_destroy_ad()
	is_showing = false
	MusicPlayer.set_ad_paused(false)
	last_error = error.message if error and not error.message.is_empty() else "Failed to show ad"
	ad_failed.emit(last_error)
	ad_state_changed.emit()
	load_rewarded_ad()


func _exit_tree() -> void:
	MusicPlayer.set_ad_paused(false)


func _on_user_earned_reward(item: RewardedItem) -> void:
	var amount := clampi(item.amount, 1, GameManager.MAX_LIVES) if (item != null and item.amount > 0) else REWARD_AMOUNT
	var item_name := REWARD_NAME
	if item != null and not item.type.is_empty():
		item_name = item.type

	GameManager.grant_lives(amount)
	reward_granted.emit(amount, item_name)
	ad_state_changed.emit()


func _destroy_ad() -> void:
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
		_rewarded_ad = null
