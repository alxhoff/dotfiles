// Dotfiles: make Firefox behave more like it stays focused (append via install-always-focused.sh).
// Tradeoff: higher CPU/battery; focusmanager.testmode can confuse IME/dead keys on some setups.
//
// Does NOT stop every site: blur/focus and some APIs may still detect background.
// For Page Visibility (document.hidden): install AMO "Disable Page Visibility API".

user_pref("focusmanager.testmode", true);
user_pref("media.block-play-until-in-foreground", false);
user_pref("dom.timeout.enable_budget_timer_throttling", false);
user_pref("dom.min_background_timeout_value", 4);
user_pref("dom.timeout.throttling_delay", 0);
user_pref("dom.timeout.budget_throttling_max_delay", 0);