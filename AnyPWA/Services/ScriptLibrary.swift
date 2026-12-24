import Foundation

enum ScriptLibrary {
    /// Advanced YouTube & YouTube Music ad blocker:
    /// - Deep-prunes ad objects from JSON.parse, fetch (json + text), XHR, and initial player globals
    /// - Drops ad-break / telemetry network requests
    /// - Mutes, accelerates (16x), safely skips fallback ads, and restores user playback rate
    /// - Programmatically closes ONLY upsell/promo dialogs without hiding normal YTM menu backdrops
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
        'adPlacementRenderer',
        'audioAdRenderer',
        'instreamVideoAdRenderer',
        'adBreakServiceRenderer',
        'linearAdSequenceRenderer',
        'playerLegacyDesktopWatchAdsRenderer',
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

      function isPlayerOrFeedEndpoint(url) {
        if (!url || typeof url !== 'string') return false;
        return (
          url.includes('/youtubei/v1/player') ||
          url.includes('/youtubei/v1/next') ||
          url.includes('/youtubei/v1/browse') ||
          url.includes('/youtubei/v1/search')
        );
      }

      function pruneAds(obj, depth = 0) {
        if (!obj || typeof obj !== 'object' || depth > 14) return obj;
        if (Array.isArray(obj)) {
          for (let i = obj.length - 1; i >= 0; i--) {
            const item = obj[i];
            if (item && typeof item === 'object') {
              if (
                item.adSlotRenderer ||
                item.adPlacementRenderer ||
                item.audioAdRenderer ||
                item.instreamVideoAdRenderer ||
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

      // 3. Hook window.fetch (supports Request objects + both res.json() and res.text())
      const origFetch = window.fetch;
      if (typeof origFetch === 'function') {
        window.fetch = async function(input, init) {
          const url = typeof input === 'string' ? input : (input && input.url ? String(input.url) : '');
          if (shouldBlockUrl(url)) {
            reportBlock(1);
            return new Response('{}', {
              status: 200,
              headers: { 'Content-Type': 'application/json' }
            });
          }
          const res = await origFetch.apply(this, arguments);
          try {
            if (isPlayerOrFeedEndpoint(url)) {
              const origJson = res.json.bind(res);
              res.json = async function() {
                const data = await origJson();
                return pruneAds(data);
              };
              const origText = res.text.bind(res);
              res.text = async function() {
                const raw = await origText();
                try {
                  if (raw && (raw.includes('adPlacements') || raw.includes('playerAds') || raw.includes('adSlots') || raw.includes('audioAdRenderer'))) {
                    const parsed = origJSONParse(raw);
                    pruneAds(parsed);
                    return JSON.stringify(parsed);
                  }
                } catch (_) {}
                return raw;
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

      // 5. Inject targeted CSS (never hides normal YTM menu/playlist overlay backdrops!)
      function injectStyles() {
        if (document.getElementById('anypwa-yt-style')) return;
        const style = document.createElement('style');
        style.id = 'anypwa-yt-style';
        style.textContent = `
          ytmusic-mealbar-promo-renderer,
          ytmusic-statement-banner-renderer,
          ytmusic-upsell-dialog-renderer,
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
        `;
        (document.head || document.documentElement).appendChild(style);
      }

      // 6. Smooth fallback ad accelerator/skipper + targeted upsell dialog closer
      let savedMutedState = null;
      let savedPlaybackRate = null;
      let adSkipCounted = false;

      function closeUpsellDialogsOnly() {
        const upsellSelectors = [
          'ytmusic-upsell-dialog-renderer',
          'ytmusic-mealbar-promo-renderer',
          'ytd-mealbar-promo-renderer',
          'ytd-enforcement-message-view-model',
          'yt-upsell-dialog-renderer'
        ];
        for (const sel of upsellSelectors) {
          const nodes = document.querySelectorAll(sel);
          nodes.forEach((node) => {
            try {
              const dismissBtn = node.querySelector('#dismiss-button button, #dismiss-button, .dismiss-button button');
              if (dismissBtn) dismissBtn.click();
              const dialog = node.closest('tp-yt-paper-dialog');
              if (dialog && dialog.opened) {
                if (typeof dialog.close === 'function') dialog.close();
                else dialog.removeAttribute('opened');
              }
            } catch (_) {}
          });
        }
      }

      function tick() {
        injectStyles();

        const player = document.querySelector('#movie_player, .html5-video-player');
        const isAdPlaying = Boolean(
          player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'))
        );

        const media = document.querySelector('video');
        if (isAdPlaying && media) {
          if (savedMutedState === null) savedMutedState = media.muted;
          if (savedPlaybackRate === null) savedPlaybackRate = media.playbackRate || 1;
          media.muted = true;
          try { media.playbackRate = 16; } catch (_) {}
          if (Number.isFinite(media.duration) && media.duration > 0.3 && media.duration < 180) {
            media.currentTime = Math.max(0, media.duration - 0.1);
          }
          if (!adSkipCounted) {
            adSkipCounted = true;
            reportBlock(1);
          }
        } else if (!isAdPlaying && (savedMutedState !== null || savedPlaybackRate !== null) && media) {
          if (savedMutedState !== null) media.muted = savedMutedState;
          if (savedPlaybackRate !== null) {
            try { media.playbackRate = savedPlaybackRate; } catch (_) {}
          }
          savedMutedState = null;
          savedPlaybackRate = null;
          adSkipCounted = false;
        }

        // Click any skip / dismiss ad buttons immediately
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

        closeUpsellDialogsOnly();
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

    /// Keeps audio playing smoothly when switching apps or locking the screen:
    /// - Visibility/pagehide spoofing
    /// - Involuntary background-pause guard (resumes if WebKit auto-pauses when locking screen)
    /// - Lock Screen / AirPods media control bridge + Now Playing metadata sync
    /// - Auto-confirms "Are you still listening?" / "Continue watching?" prompts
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

      let bgGuardUntil = 0;
      let wasPlayingBeforeBg = false;
      let userExplicitlyPaused = false;

      function getPrimaryMedia() {
        const list = Array.from(document.querySelectorAll('video, audio'));
        return list.find((m) => !m.paused && m.readyState > 0) || list.find((m) => m.src || m.currentSrc) || list[0] || null;
      }

      function attachMediaWatchers(media) {
        if (!media || media.__anypwaWatched) return;
        media.__anypwaWatched = true;
        media.addEventListener('play', () => {
          userExplicitlyPaused = false;
          wasPlayingBeforeBg = true;
        });
        media.addEventListener('pause', () => {
          if (Date.now() < bgGuardUntil && wasPlayingBeforeBg && !userExplicitlyPaused) {
            setTimeout(() => {
              if (!userExplicitlyPaused && media.paused) {
                media.play().catch(() => {});
              }
            }, 120);
          }
        });
      }

      // Invoked from native Swift on didEnterBackground
      window.__anypwaOnBackground = function() {
        const media = getPrimaryMedia();
        if (media) {
          attachMediaWatchers(media);
          wasPlayingBeforeBg = !media.paused;
          if (wasPlayingBeforeBg) {
            bgGuardUntil = Date.now() + 2500;
            setTimeout(() => {
              if (!userExplicitlyPaused && media.paused) {
                media.play().catch(() => {});
              }
            }, 250);
          }
        }
      };

      // Invoked from native Swift (Lock Screen, AirPods, Sleep Timer, Interruption Resume)
      window.__anypwaMediaControl = function(cmd) {
        const media = getPrimaryMedia();
        if (media) attachMediaWatchers(media);

        if (cmd === 'pause') {
          userExplicitlyPaused = true;
          bgGuardUntil = 0;
          if (media && !media.paused) media.pause();
          return;
        }
        if (cmd === 'play') {
          userExplicitlyPaused = false;
          if (media) media.play().catch(() => {});
          return;
        }
        if (cmd === 'resumeIfWasPlaying') {
          if (wasPlayingBeforeBg && !userExplicitlyPaused && media && media.paused) {
            media.play().catch(() => {});
          }
          return;
        }
        if (cmd === 'toggle') {
          if (media) {
            if (media.paused) {
              userExplicitlyPaused = false;
              media.play().catch(() => {});
            } else {
              userExplicitlyPaused = true;
              media.pause();
            }
          }
          return;
        }
        if (cmd === 'next') {
          const btn = document.querySelector('.next-button, ytmusic-player-bar .next-button, .ytp-next-button');
          if (btn) btn.click();
          return;
        }
        if (cmd === 'prev') {
          const btn = document.querySelector('.previous-button, ytmusic-player-bar .previous-button, .ytp-prev-button');
          if (btn) btn.click();
          return;
        }
      };

      // Sync Now Playing metadata back to native MPNowPlayingInfoCenter
      function reportNowPlaying() {
        try {
          const media = getPrimaryMedia();
          if (!media) return;
          attachMediaWatchers(media);

          let title = '';
          let artist = '';
          if (navigator.mediaSession && navigator.mediaSession.metadata) {
            title = navigator.mediaSession.metadata.title || '';
            artist = navigator.mediaSession.metadata.artist || '';
          }
          if (!title) {
            const tEl = document.querySelector('ytmusic-player-bar .title, .ytmusic-player-bar .title');
            if (tEl) title = (tEl.textContent || '').trim();
          }
          if (!artist) {
            const aEl = document.querySelector('ytmusic-player-bar .byline, .ytmusic-player-bar .byline');
            if (aEl) artist = (aEl.textContent || '').trim();
          }
          if (!title) title = (document.title || '').replace(/\s*-\s*YouTube Music$/i, '').trim();

          window.webkit?.messageHandlers?.anypwa?.postMessage({
            type: 'nowPlaying',
            title: title,
            artist: artist,
            duration: Number.isFinite(media.duration) ? media.duration : 0,
            elapsed: Number.isFinite(media.currentTime) ? media.currentTime : 0,
            isPlaying: !media.paused
          });
        } catch (_) {}
      }

      // Auto-dismiss "Are you still listening?" prompts & sync Now Playing metadata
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
          reportNowPlaying();
        } catch (_) {}
      }, 2000);
    })();
    """#

    /// Smart popup blocker: allows OAuth popups & same-origin links, blocks cross-origin ad popunders,
    /// and hides banners / cookie consent walls.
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
            const raw = String(url || '').trim();
            if (!raw) return null;
            const lower = raw.toLowerCase();

            // Always allow OAuth login popups
            if (ALLOWED_OAUTH.some((tok) => lower.includes(tok))) {
              return origOpen.apply(this, arguments);
            }

            // Allow same-origin / relative links (open cleanly in current view instead of breaking general sites)
            try {
              const resolved = new URL(raw, location.href);
              if (resolved.origin === location.origin) {
                location.href = resolved.href;
                return window;
              }
            } catch (_) {}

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

    /// iPhone PWA polish:
    /// - Ensures viewport-fit=cover so env(safe-area-inset-bottom) works properly
    /// - Responsive iPhone layout & Home-Bar safe-area padding for music.youtube.com
    /// - Prevents iOS input auto-zoom
    /// - Live Audio-Only / Battery Saver toggle (keeps <video> audio decoding alive while hiding video surface)
    /// - Syncs page theme-color back to native iOS status bar & safe areas
    static func pwaPolishScript(zoomScale: Double, audioOnlyMode: Bool) -> String {
        let clamped = max(0.75, min(1.5, zoomScale))
        let audioOnlyFlag = audioOnlyMode ? "true" : "false"
        return """
        (function() {
          function applyZoom(scale) {
            try {
              document.documentElement.style.zoom = String(scale);
            } catch (_) {}
          }
          window.__anypwaSetZoom = applyZoom;
          applyZoom(\(clamped));

          // Ensure viewport-fit=cover for notched / Dynamic Island iPhones
          try {
            let vp = document.querySelector('meta[name="viewport"]');
            if (vp) {
              const content = vp.getAttribute('content') || '';
              if (!content.includes('viewport-fit=cover')) {
                vp.setAttribute('content', content + (content ? ', ' : '') + 'viewport-fit=cover');
              }
            }
          } catch (_) {}

          // Audio-only battery saver mode (uses opacity 0.01 instead of display:none so WebKit keeps audio alive!)
          function applyAudioOnly(enabled) {
            try {
              let style = document.getElementById('anypwa-audio-only-style');
              if (!enabled) {
                if (style) style.remove();
                return;
              }
              if (!style) {
                style = document.createElement('style');
                style.id = 'anypwa-audio-only-style';
                (document.head || document.documentElement).appendChild(style);
              }
              style.textContent = `
                #song-video video,
                .html5-video-player video {
                  opacity: 0.01 !important;
                  pointer-events: none !important;
                }
                #song-image {
                  display: flex !important;
                  opacity: 1 !important;
                  visibility: visible !important;
                }
              `;
            } catch (_) {}
          }
          window.__anypwaSetAudioOnly = applyAudioOnly;
          applyAudioOnly(\(audioOnlyFlag));

          // Responsive iPhone & Safe-Area Home Bar polish for YouTube Music
          function applyYTMMobilePolish() {
            const host = (location.hostname || '').toLowerCase();
            if (!host.includes('music.youtube.com')) return;
            if (document.getElementById('anypwa-ytm-mobile-style')) return;
            const style = document.createElement('style');
            style.id = 'anypwa-ytm-mobile-style';
            style.textContent = `
              /* Prevent iOS input focus zoom */
              input, textarea {
                font-size: 16px !important;
              }
              /* Hide desktop cast icon & upgrade clutter */
              ytmusic-cast-button,
              .cast-button {
                display: none !important;
              }
              /* Lift bottom player bar cleanly above iPhone Home Bar */
              ytmusic-player-bar,
              #player-bar-background {
                padding-bottom: env(safe-area-inset-bottom, 0px) !important;
                box-sizing: content-box !important;
                background-color: #030303 !important;
              }
              @media (max-width: 768px) {
                html, body {
                  overflow-x: hidden !important;
                  max-width: 100vw !important;
                }
                ytmusic-player-bar .left-controls {
                  gap: 2px !important;
                }
                ytmusic-player-bar .middle-controls {
                  max-width: 58vw !important;
                }
                ytmusic-player-bar .right-controls-buttons {
                  gap: 2px !important;
                }
                ytmusic-app-layout {
                  --ytmusic-player-bar-height: 72px;
                }
              }
            `;
            (document.head || document.documentElement).appendChild(style);
          }
          applyYTMMobilePolish();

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
