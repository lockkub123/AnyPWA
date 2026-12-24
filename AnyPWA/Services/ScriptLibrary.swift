import Foundation

enum ScriptLibrary {
    /// Advanced YouTube & YouTube Music ad blocker:
    /// - Deep-prunes ad objects from JSON.parse, fetch responses, XHR, and initial player globals
    /// - Drops ad-break / telemetry network requests
    /// - Mutes & fast-forwards any fallback ad that slips through and auto-clicks skip buttons
    /// - Auto-dismisses YouTube Music Premium upsells, banners, and anti-adblock modals
    static let youtubeAdBlockScript: String = #"""
    (function() {
      const host = (location.hostname || '').toLowerCase();
      const isYT = host === 'youtube.com' || host.endsWith('.youtube.com') || host === 'youtu.be';
      if (!isYT) return;

      if (window.__anypwaYTShieldInstalled) return;
      window.__anypwaYTShieldInstalled = true;

      const reportBlock = (n = 1) => {
        try {
          window.webkit?.messageHandlers?.anypwa?.postMessage({ type: 'adBlocked', count: n });
        } catch (_) {}
      };

      const AD_KEYS = new Set([
        'adPlacements',
        'playerAds',
        'adSlots',
        'adBreakHeartbeatParams',
        'adBreakParams',
        'adInfoRenderer',
        'promotedSparklesWebRenderer',
        'promotedSparklesTextSearchRenderer',
        'promotedVideoRenderer',
        'bannerPromoRenderer',
        'mealbarPromoRenderer',
        'statementBannerRenderer',
        'adSlotRenderer',
        'displayAdRenderer',
        'actionCompanionAdRenderer',
        'compactPromotedItemRenderer',
        'inFeedAdLayoutRenderer',
        'brandVideoSingletonRenderer'
      ]);

      const BLOCKED_URL_PARTS = [
        '/youtubei/v1/player/ad_break',
        '/api/stats/ads',
        '/pagead/',
        '/ptracking',
        '/get_midroll_info',
        '/pcs/activeview',
        'doubleclick.net/',
        'googlesyndication.com/',
        'googleadservices.com/'
      ];

      function shouldBlockUrl(url) {
        if (!url || typeof url !== 'string') return false;
        const lower = url.toLowerCase();
        for (let i = 0; i < BLOCKED_URL_PARTS.length; i++) {
          if (lower.includes(BLOCKED_URL_PARTS[i])) return true;
        }
        return false;
      }

      function pruneAds(obj, depth = 0) {
        if (!obj || typeof obj !== 'object' || depth > 14) return obj;
        if (Array.isArray(obj)) {
          for (let i = obj.length - 1; i >= 0; i--) {
            const item = obj[i];
            if (item && typeof item === 'object') {
              if (
                item.adSlotRenderer ||
                item.promotedSparklesWebRenderer ||
                item.promotedSparklesTextSearchRenderer ||
                item.compactPromotedItemRenderer ||
                item.bannerPromoRenderer ||
                item.statementBannerRenderer ||
                item.inFeedAdLayoutRenderer ||
                item.displayAdRenderer
              ) {
                obj.splice(i, 1);
                reportBlock(1);
                continue;
              }
              pruneAds(item, depth + 1);
            }
          }
          return obj;
        }

        const keys = Object.keys(obj);
        for (let i = 0; i < keys.length; i++) {
          const k = keys[i];
          if (AD_KEYS.has(k)) {
            if (k === 'adPlacements' || k === 'playerAds' || k === 'adSlots') {
              if (Array.isArray(obj[k]) && obj[k].length > 0) reportBlock(obj[k].length);
              obj[k] = [];
            } else {
              delete obj[k];
              reportBlock(1);
            }
            continue;
          }
          const val = obj[k];
          if (val && typeof val === 'object') {
            pruneAds(val, depth + 1);
          }
        }
        return obj;
      }

      // 1. Hook JSON.parse for YouTube player/browse payloads
      const origJSONParse = JSON.parse;
      JSON.parse = function(text, reviver) {
        const result = origJSONParse.call(this, text, reviver);
        try {
          if (
            result &&
            typeof result === 'object' &&
            (result.adPlacements || result.playerAds || result.adSlots || result.responseContext || result.contents)
          ) {
            pruneAds(result);
          }
        } catch (_) {}
        return result;
      };

      // 2. Hook global initial responses
      function trapGlobal(name) {
        let current = window[name];
        try {
          if (current && typeof current === 'object') pruneAds(current);
          Object.defineProperty(window, name, {
            configurable: true,
            enumerable: true,
            get() { return current; },
            set(val) {
              try {
                if (val && typeof val === 'object') pruneAds(val);
              } catch (_) {}
              current = val;
            }
          });
        } catch (_) {}
      }
      trapGlobal('ytInitialPlayerResponse');
      trapGlobal('ytInitialData');

      // 3. Hook window.fetch
      const origFetch = window.fetch;
      if (typeof origFetch === 'function') {
        window.fetch = async function(input, init) {
          const url = typeof input === 'string' ? input : (input?.url || '');
          if (shouldBlockUrl(url)) {
            reportBlock(1);
            return new Response('{}', {
              status: 200,
              headers: { 'Content-Type': 'application/json' }
            });
          }
          const res = await origFetch.apply(this, arguments);
          try {
            if (url.includes('/youtubei/v1/player') || url.includes('/youtubei/v1/next') || url.includes('/youtubei/v1/browse')) {
              const origJson = res.json.bind(res);
              res.json = async function() {
                const data = await origJson();
                return pruneAds(data);
              };
            }
          } catch (_) {}
          return res;
        };
      }

      // 4. Hook XMLHttpRequest
      const origOpen = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function(method, url) {
        if (shouldBlockUrl(typeof url === 'string' ? url : String(url || ''))) {
          this.__anypwaBlocked = true;
          reportBlock(1);
          return origOpen.call(this, method, 'data:application/json,{}', true);
        }
        return origOpen.apply(this, arguments);
      };

      // 5. Inject CSS to hide Upgrade tab, promos, banners & upsell dialogs
      function injectStyles() {
        if (document.getElementById('anypwa-yt-style')) return;
        const style = document.createElement('style');
        style.id = 'anypwa-yt-style';
        style.textContent = `
          ytmusic-mealbar-promo-renderer,
          ytmusic-statement-banner-renderer,
          ytmusic-upsell-dialog-renderer,
          ytmusic-fullbleed-overlay-renderer,
          ytmusic-background-promo-renderer,
          ytmusic-pivot-bar-item-renderer[tab-id="SPunlimited"],
          ytmusic-guide-entry-renderer a[href*="premium"],
          ytd-ad-slot-renderer,
          ytd-banner-promo-renderer,
          ytd-statement-banner-renderer,
          ytd-mealbar-promo-renderer,
          ytd-display-ad-renderer,
          ytd-promoted-sparkles-web-renderer,
          ytd-compact-promoted-item-renderer,
          ytd-action-companion-ad-renderer,
          ytd-in-feed-ad-layout-renderer,
          ytm-promoted-sparkles-web-renderer,
          ytm-ad-slot-renderer,
          ytm-statement-banner-renderer,
          ytm-mealbar-promo-renderer,
          ytm-companion-ad-renderer,
          .ytp-ad-overlay-container,
          .ytp-ad-message-container,
          .ytp-ad-module,
          #masthead-ad,
          #player-ads,
          .video-ads,
          tp-yt-paper-dialog:has(ytmusic-mealbar-promo-renderer),
          tp-yt-paper-dialog:has(ytmusic-upsell-dialog-renderer),
          ytd-enforcement-message-view-model,
          yt-upsell-dialog-renderer,
          ad-slot-renderer {
            display: none !important;
            visibility: hidden !important;
            height: 0 !important;
            min-height: 0 !important;
            overflow: hidden !important;
            pointer-events: none !important;
          }
          tp-yt-iron-overlay-backdrop.opened {
            opacity: 0 !important;
            pointer-events: none !important;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      }

      // 6. Fallback ad skipper + upsell auto-dismisser
      let savedMutedState = null;
      let adSkipCounted = false;

      function tick() {
        injectStyles();

        const player = document.querySelector('#movie_player, .html5-video-player');
        const isAdPlaying = Boolean(
          player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'))
        );

        const media = document.querySelector('video');
        if (isAdPlaying && media) {
          if (savedMutedState === null) savedMutedState = media.muted;
          media.muted = true;
          if (Number.isFinite(media.duration) && media.duration > 0.2) {
            media.currentTime = Math.max(0, media.duration - 0.05);
          }
          if (!adSkipCounted) {
            adSkipCounted = true;
            reportBlock(1);
          }
        } else if (!isAdPlaying && savedMutedState !== null && media) {
          media.muted = savedMutedState;
          savedMutedState = null;
          adSkipCounted = false;
        }

        // Click any skip / dismiss ad buttons
        const skipSelectors = [
          '.ytp-skip-ad-button',
          '.ytp-ad-skip-button',
          '.ytp-ad-skip-button-modern',
          '.ytp-ad-overlay-close-button',
          '.videoAdUiSkipButton'
        ];
        for (const sel of skipSelectors) {
          const btn = document.querySelector(sel);
          if (btn && btn.offsetParent !== null) {
            btn.click();
            reportBlock(1);
          }
        }

        // Dismiss "No thanks" / upsell dialogs
        const upsells = document.querySelectorAll(
          'ytmusic-upsell-dialog-renderer #dismiss-button button, ytmusic-mealbar-promo-renderer #dismiss-button button, ytd-mealbar-promo-renderer #dismiss-button button'
        );
        upsells.forEach((btn) => {
          try { btn.click(); } catch (_) {}
        });
      }

      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', injectStyles, { once: true });
      } else {
        injectStyles();
      }

      setInterval(tick, 400);
    })();
    """#

    /// SponsorBlock integration for YouTube & YouTube Music
    static let sponsorBlockScript: String = #"""
    (function() {
      const host = (location.hostname || '').toLowerCase();
      if (!host.includes('youtube.com')) return;
      if (window.__anypwaSponsorBlockInstalled) return;
      window.__anypwaSponsorBlockInstalled = true;

      const CATEGORIES = ['sponsor', 'selfpromo', 'interaction', 'music_offtopic'];
      let currentVideoId = null;
      let segments = [];
      let lastSkipTime = 0;

      function extractVideoId() {
        try {
          const params = new URLSearchParams(location.search);
          const v = params.get('v');
          if (v && v.length === 11) return v;
        } catch (_) {}
        const player = document.querySelector('#movie_player');
        if (player && typeof player.getVideoData === 'function') {
          const d = player.getVideoData();
          if (d && d.video_id) return d.video_id;
        }
        return null;
      }

      async function fetchSegments(videoId) {
        try {
          const q = encodeURIComponent(JSON.stringify(CATEGORIES));
          const res = await fetch(`https://sponsor.ajay.app/api/skipSegments?videoID=${videoId}&categories=${q}`);
          if (!res.ok) {
            segments = [];
            return;
          }
          const data = await res.json();
          segments = Array.isArray(data) ? data : [];
        } catch (_) {
          segments = [];
        }
      }

      function check() {
        const vid = extractVideoId();
        if (vid && vid !== currentVideoId) {
          currentVideoId = vid;
          segments = [];
          fetchSegments(vid);
        }
        if (!segments.length) return;
        const media = document.querySelector('video');
        if (!media || media.paused) return;
        const t = media.currentTime;
        const now = Date.now();
        if (now - lastSkipTime < 1200) return;
        for (const seg of segments) {
          const pair = seg.segment;
          if (!Array.isArray(pair) || pair.length !== 2) continue;
          const [start, end] = pair;
          if (t >= start && t < end - 0.3) {
            media.currentTime = end;
            lastSkipTime = now;
            try {
              window.webkit?.messageHandlers?.anypwa?.postMessage({ type: 'adBlocked', count: 1 });
            } catch (_) {}
            break;
          }
        }
      }

      setInterval(check, 600);
    })();
    """#

    /// Keeps audio playing smoothly when switching apps or locking the screen,
    /// and auto-confirms "Are you still listening?" / "Continue watching?" prompts.
    static let backgroundAudioScript: String = #"""
    (function() {
      if (window.__anypwaBgAudioInstalled) return;
      window.__anypwaBgAudioInstalled = true;

      try {
        Object.defineProperty(document, 'hidden', { get: () => false, configurable: true });
        Object.defineProperty(document, 'webkitHidden', { get: () => false, configurable: true });
        Object.defineProperty(document, 'visibilityState', { get: () => 'visible', configurable: true });
        Object.defineProperty(document, 'webkitVisibilityState', { get: () => 'visible', configurable: true });
        document.hasFocus = () => true;
      } catch (_) {}

      const BLOCKED_EVENTS = new Set([
        'visibilitychange',
        'webkitvisibilitychange',
        'pagehide',
        'freeze'
      ]);

      const origDocAdd = document.addEventListener;
      document.addEventListener = function(type, listener, options) {
        if (BLOCKED_EVENTS.has(type)) return;
        return origDocAdd.call(this, type, listener, options);
      };

      const origWinAdd = window.addEventListener;
      window.addEventListener = function(type, listener, options) {
        if (BLOCKED_EVENTS.has(type)) return;
        return origWinAdd.call(this, type, listener, options);
      };

      // Auto-dismiss "Are you still listening?" prompts on YouTube Music / YouTube
      setInterval(() => {
        try {
          const confirmSelectors = [
            'ytmusic-you-there-renderer #button button',
            'ytmusic-you-there-renderer tp-yt-paper-button',
            'yt-confirm-dialog-renderer #confirm-button button',
            'yt-confirm-dialog-renderer #confirm-button'
          ];
          for (const sel of confirmSelectors) {
            const btn = document.querySelector(sel);
            if (btn && btn.offsetParent !== null) {
              btn.click();
            }
          }
        } catch (_) {}
      }, 2500);
    })();
    """#

    /// Blocks popups/popunders (while permitting OAuth login popups) and hides banners/cookie walls.
    static func bannerAndPopupBlockerScript(hideBanners: Bool, hideCookies: Bool) -> String {
        let bannerFlag = hideBanners ? "true" : "false"
        let cookieFlag = hideCookies ? "true" : "false"
        return """
        (function() {
          if (window.__anypwaBannerGuardInstalled) return;
          window.__anypwaBannerGuardInstalled = true;

          const ALLOWED_OAUTH = [
            'accounts.google.com',
            'appleid.apple.com',
            'login.microsoftonline.com',
            'github.com/login',
            'facebook.com/v',
            'oauth',
            'auth.'
          ];

          const origOpen = window.open;
          window.open = function(url, name, specs) {
            const s = String(url || '').toLowerCase();
            if (!s) return null;
            const isOAuth = ALLOWED_OAUTH.some((tok) => s.includes(tok));
            if (isOAuth) {
              return origOpen.apply(this, arguments);
            }
            try {
              window.webkit?.messageHandlers?.anypwa?.postMessage({ type: 'adBlocked', count: 1 });
            } catch (_) {}
            return null;
          };

          const HIDE_BANNERS = \(bannerFlag);
          const HIDE_COOKIES = \(cookieFlag);

          function applyCosmeticCSS() {
            if (document.getElementById('anypwa-cosmetic-style')) return;
            let css = '';
            if (HIDE_BANNERS) {
              css += `
                .smartbanner, #smartbanner, .smart-banner, .app-banner,
                .open-in-app-banner, [data-testid="app-banner"],
                [class*="AppBanner"], [class*="OpenInApp"],
                div[id*="google_ads_"], ins.adsbygoogle, .adsbygoogle,
                .ad-banner, .ad-container, .ad-wrapper, .sticky-ad,
                .taboola-widget, .OUTBRAIN, .mgid-widget {
                  display: none !important;
                }
              `;
            }
            if (HIDE_COOKIES) {
              css += `
                #onetrust-banner-sdk, #onetrust-consent-sdk,
                .onetrust-pc-dark-filter, .qc-cmp2-container,
                #cookie-banner, #cookie-consent, #cookieConsent,
                .cookie-banner, .cookie-consent, .cookie-notice,
                .gdpr-banner, #CybotCookiebotDialog, .cc-window,
                .fc-consent-root {
                  display: none !important;
                }
              `;
            }
            if (!css) return;
            const style = document.createElement('style');
            style.id = 'anypwa-cosmetic-style';
            style.textContent = css;
            (document.head || document.documentElement).appendChild(style);
          }

          if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', applyCosmeticCSS, { once: true });
          } else {
            applyCosmeticCSS();
          }
        })();
        """
    }

    /// Reports page theme-color back to native Swift so iOS safe areas match seamlessly,
    /// and applies per-app zoom scale cleanly.
    static func pwaPolishScript(zoomScale: Double) -> String {
        let clamped = max(0.75, min(1.5, zoomScale))
        return """
        (function() {
          function applyZoom(scale) {
            try {
              document.documentElement.style.zoom = String(scale);
            } catch (_) {}
          }
          window.__anypwaSetZoom = applyZoom;
          applyZoom(\(clamped));

          function rgbToHex(color) {
            if (!color) return null;
            color = color.trim();
            if (color.startsWith('#')) return color;
            const m = color.match(/rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)/i);
            if (!m) return null;
            const r = parseInt(m[1], 10), g = parseInt(m[2], 10), b = parseInt(m[3], 10);
            const hex = (n) => n.toString(16).padStart(2, '0');
            return '#' + hex(r) + hex(g) + hex(b);
          }

          function reportTheme() {
            try {
              const host = (location.hostname || '').toLowerCase();
              if (host.includes('music.youtube.com')) {
                window.webkit?.messageHandlers?.anypwa?.postMessage({ type: 'themeColor', hex: '#030303' });
                return;
              }
              const meta = document.querySelector('meta[name="theme-color"]');
              let hex = meta ? rgbToHex(meta.getAttribute('content')) : null;
              if (!hex && document.body) {
                const bg = getComputedStyle(document.body).backgroundColor;
                if (bg && !bg.includes('rgba(0, 0, 0, 0)') && bg !== 'transparent') {
                  hex = rgbToHex(bg);
                }
              }
              if (hex) {
                window.webkit?.messageHandlers?.anypwa?.postMessage({ type: 'themeColor', hex: hex });
              }
            } catch (_) {}
          }

          reportTheme();
          setTimeout(reportTheme, 800);
          setTimeout(reportTheme, 2200);
        })();
        """
    }
}
