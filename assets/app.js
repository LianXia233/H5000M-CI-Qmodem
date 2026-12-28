(function () {
  'use strict';

  const PRESETS = {
    standard: { blur: 3, alpha: 86, label: '标准轻透白底' },
    clear: { blur: 10, alpha: 94, label: '极简纯白高对比' },
    vibrant: { blur: 0, alpha: 78, label: '沉浸壁纸透视' }
  };
  const STORAGE_KEY = window.PAGE_PREFS_KEY || 'owrt_pages_prefs_v1';
  const WALLPAPERS = (Array.isArray(window.WALLPAPERS) && window.WALLPAPERS.length >= 2)
    ? window.WALLPAPERS
    : [
        'https://files.seeusercontent.com/2026/10/31/aE1a/145952531_p1.jpg',
        'https://files.seeusercontent.com/2026/06/29/uu4H/bg1.jpg'
      ];
  const LOCAL_WP = window.LOCAL_WALLPAPER || '';
  const DEFAULT_REMOTE_WP = WALLPAPERS[0];

  function $(id) { return document.getElementById(id); }

  function readPrefs() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      return raw ? JSON.parse(raw) : {};
    } catch {
      return {};
    }
  }

  function writePrefs(patch) {
    try {
      const next = Object.assign({}, readPrefs(), patch);
      localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
    } catch {
      // Storage unavailable; keep session-only state.
    }
  }

  function getMode() {
    return document.documentElement.getAttribute('data-overlay') || document.body.getAttribute('data-overlay') || 'standard';
  }

  let toastTimer = null;
  function showToast(msg) {
    const toast = $('toast');
    if (!toast) return;
    toast.textContent = msg;
    toast.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toast.classList.remove('show'), 2600);
  }

  function fallbackCopy(text, label) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand('copy');
      showToast('已复制' + label);
    } catch {
      showToast('复制失败，请手动选中复制');
    }
    document.body.removeChild(ta);
  }

  function copyText(text, label = '内容') {
    if (!text) {
      showToast('没有可复制的内容');
      return;
    }
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(text)
        .then(() => showToast('已复制' + label))
        .catch(() => fallbackCopy(text, label));
    } else {
      fallbackCopy(text, label);
    }
  }

  function smoothScrollBehavior() {
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth';
  }

  function setZen(enable) {
    const next = typeof enable === 'boolean' ? enable : !document.body.classList.contains('zen-mode');
    document.body.classList.toggle('zen-mode', next);
    const panel = $('wallpaperPanel');
    if (panel) panel.classList.remove('open');
    const toggleBtn = $('wallpaperToggleBtn');
    if (toggleBtn) toggleBtn.setAttribute('aria-expanded', 'false');
    if (next) showToast('已进入纯享壁纸模式，按 ESC 退出');
  }

  function initWallpaperControls() {
    const toggleBtn = $('wallpaperToggleBtn');
    const panel = $('wallpaperPanel');
    const blurSlider = $('blurSlider');
    const blurVal = $('blurValLabel');
    const alphaSlider = $('alphaSlider');
    const alphaVal = $('alphaValLabel');

    function setPanelOpen(open) {
      if (!panel || !toggleBtn) return;
      panel.classList.toggle('open', open);
      toggleBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
    }

    if (toggleBtn && panel) {
      toggleBtn.addEventListener('click', e => {
        e.stopPropagation();
        setPanelOpen(!panel.classList.contains('open'));
      });
      panel.addEventListener('click', e => e.stopPropagation());
      document.addEventListener('click', e => {
        if (panel.classList.contains('open') && !panel.contains(e.target) && !toggleBtn.contains(e.target)) {
          setPanelOpen(false);
        }
      });
    }

    function syncThumbActive() {
      const current = window.currentWallpaperUrl || DEFAULT_REMOTE_WP;
      document.querySelectorAll('.wp-thumb-btn').forEach(btn => {
        let target = null;
        if (btn.hasAttribute('data-wp-local')) {
          target = btn.getAttribute('data-wp-local') || LOCAL_WP;
        } else {
          const idx = Number(btn.getAttribute('data-wp-index'));
          target = WALLPAPERS[idx];
        }
        btn.classList.toggle('active', !!target && target === current);
        btn.setAttribute('aria-pressed', target === current ? 'true' : 'false');
      });
    }

    function applyWallpaper(url, persist, msg) {
      if (!url) return;
      window.currentWallpaperUrl = url;
      document.documentElement.style.setProperty('--wallpaper-url', `url('${url}')`);
      syncThumbActive();
      if (persist) writePrefs({ wallpaperUrl: url });
      if (msg) showToast(msg);
    }

    document.querySelectorAll('.wp-thumb-btn').forEach(btn => {
      btn.addEventListener('click', () => {
        let url = null;
        let label = '';
        if (btn.hasAttribute('data-wp-local')) {
          url = btn.getAttribute('data-wp-local') || LOCAL_WP;
          label = '本地典藏壁纸';
        } else {
          const idx = Number(btn.getAttribute('data-wp-index'));
          url = WALLPAPERS[idx];
          label = `壁纸 ${idx + 1}`;
        }
        if (url) applyWallpaper(url, true, `已切换至${label}`);
      });
    });

    function setMode(mode, persist = true, notify = false) {
      if (!PRESETS[mode]) mode = 'standard';
      document.documentElement.setAttribute('data-overlay', mode);
      document.body.setAttribute('data-overlay', mode);
      document.documentElement.style.removeProperty('--wallpaper-blur');
      document.documentElement.style.removeProperty('--card-alpha');

      const p = PRESETS[mode];
      if (blurSlider) blurSlider.value = String(p.blur);
      if (blurVal) blurVal.textContent = `${p.blur}px`;
      if (alphaSlider) alphaSlider.value = String(p.alpha);
      if (alphaVal) alphaVal.textContent = `${p.alpha}%`;

      document.querySelectorAll('.wp-mode-btn').forEach(b => {
        const active = b.getAttribute('data-overlay-mode') === mode;
        b.classList.toggle('active', active);
        b.setAttribute('aria-pressed', active ? 'true' : 'false');
      });

      if (persist) writePrefs({ overlayMode: mode, blur: null, alpha: null });
      if (notify) showToast(`外观模式：${p.label}`);
    }

    document.querySelectorAll('.wp-mode-btn').forEach(btn => {
      btn.addEventListener('click', () => setMode(btn.getAttribute('data-overlay-mode'), true, true));
    });

    if (blurSlider) {
      blurSlider.addEventListener('input', e => {
        const v = e.target.value;
        document.documentElement.style.setProperty('--wallpaper-blur', `${v}px`);
        if (blurVal) blurVal.textContent = `${v}px`;
        writePrefs({ blur: Number(v) });
      });
    }

    if (alphaSlider) {
      alphaSlider.addEventListener('input', e => {
        const v = e.target.value;
        document.documentElement.style.setProperty('--card-alpha', (v / 100).toFixed(2));
        if (alphaVal) alphaVal.textContent = `${v}%`;
        writePrefs({ alpha: Number(v) });
      });
    }

    // Restore saved state or sync sliders to current defaults.
    const prefs = readPrefs();
    const mode = getMode();
    setMode(mode, false, false);
    if (typeof prefs.blur === 'number') {
      document.documentElement.style.setProperty('--wallpaper-blur', `${prefs.blur}px`);
      if (blurSlider) blurSlider.value = String(prefs.blur);
      if (blurVal) blurVal.textContent = `${prefs.blur}px`;
    }
    if (typeof prefs.alpha === 'number') {
      document.documentElement.style.setProperty('--card-alpha', (prefs.alpha / 100).toFixed(2));
      if (alphaSlider) alphaSlider.value = String(prefs.alpha);
      if (alphaVal) alphaVal.textContent = `${prefs.alpha}%`;
    }
    const initUrl = prefs.wallpaperUrl && (WALLPAPERS.includes(prefs.wallpaperUrl) || (LOCAL_WP && prefs.wallpaperUrl === LOCAL_WP))
      ? prefs.wallpaperUrl
      : (window.currentWallpaperUrl || DEFAULT_REMOTE_WP);
    applyWallpaper(initUrl, false);

    const zenBtn = $('zenModeBtn');
    const zenExitBtn = $('zenExitBtn');
    if (zenBtn) zenBtn.addEventListener('click', () => setZen(true));
    if (zenExitBtn) zenExitBtn.addEventListener('click', () => setZen(false));

    window.addEventListener('keydown', e => {
      if (e.key !== 'Escape') return;
      if (document.body.classList.contains('zen-mode')) {
        setZen(false);
        return;
      }
      if (panel && panel.classList.contains('open')) {
        setPanelOpen(false);
      }
    });
  }

  function initHeaderAndNav() {
    const mobileBtn = $('mobileMenuBtn');
    const navLinks = $('navLinks');
    const progressBar = $('readingProgress');
    const backTopBtn = $('backToTopBtn');
    const header = document.querySelector('.site-header');

    function setMenuOpen(open) {
      if (!navLinks || !mobileBtn) return;
      navLinks.classList.toggle('open', open);
      mobileBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
      mobileBtn.setAttribute('aria-label', open ? '收起菜单' : '展开菜单');
    }

    if (mobileBtn && navLinks) {
      mobileBtn.addEventListener('click', e => {
        e.stopPropagation();
        setMenuOpen(!navLinks.classList.contains('open'));
      });
      navLinks.querySelectorAll('a').forEach(a => {
        a.addEventListener('click', () => setMenuOpen(false));
      });
      document.addEventListener('click', e => {
        if (!navLinks.classList.contains('open')) return;
        if (header && !header.contains(e.target)) setMenuOpen(false);
      });
      window.addEventListener('resize', () => {
        if (window.innerWidth > 1060) setMenuOpen(false);
      });
      window.addEventListener('keydown', e => {
        if (e.key === 'Escape' && navLinks.classList.contains('open')) {
          setMenuOpen(false);
          mobileBtn.focus();
        }
      });
    }

    const navAnchors = navLinks ? Array.from(navLinks.querySelectorAll('a[href^="#"]')) : [];
    const sectionIds = navAnchors.map(a => a.getAttribute('href').slice(1)).filter(Boolean);

    function onScroll() {
      if (progressBar) {
        const doc = document.documentElement;
        const maxScroll = Math.max(1, doc.scrollHeight - window.innerHeight);
        progressBar.style.width = `${Math.min(100, Math.max(0, (window.scrollY / maxScroll) * 100))}%`;
      }
      if (backTopBtn) backTopBtn.classList.toggle('visible', window.scrollY > 600);

      let currentId = '';
      const threshold = (header ? header.offsetHeight : 66) + 90;
      for (const id of sectionIds) {
        const el = $(id);
        if (el && el.getBoundingClientRect().top <= threshold) currentId = id;
      }
      navAnchors.forEach(a => {
        const active = a.getAttribute('href') === `#${currentId}`;
        a.classList.toggle('active', active);
        if (active) a.setAttribute('aria-current', 'true');
        else a.removeAttribute('aria-current');
      });
    }

    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();

    if (backTopBtn) {
      backTopBtn.addEventListener('click', () => window.scrollTo({ top: 0, behavior: smoothScrollBehavior() }));
    }

    document.addEventListener('click', e => {
      const copyBtn = e.target.closest('[data-copy]');
      if (copyBtn) {
        copyText(copyBtn.getAttribute('data-copy') || '', copyBtn.getAttribute('data-copy-label') || '内容');
      }
    });
  }

  window.appCopy = copyText;
  window.appCommonUI = { initHeaderAndNav, initWallpaperControls, copyText, showToast, smoothScrollBehavior };
})();


(function () {
  'use strict';

  const { copyText, showToast, smoothScrollBehavior, initHeaderAndNav, initWallpaperControls } = window.appCommonUI;

  const REPO_OWNER = 'LianXia233';
  const REPO_NAME = 'H5000M-CI-Qmodem';
  const RELEASES_PAGE = `https://github.com/${REPO_OWNER}/${REPO_NAME}/releases`;
  const API_URL = `https://api.github.com/repos/${REPO_OWNER}/${REPO_NAME}/releases?per_page=100`;
  const CACHE_KEY = 'qmodem_releases_cache_v1';
  const CACHE_TTL_MS = 15 * 60 * 1000;

  const SVG_COPY = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" aria-hidden="true"><rect width="14" height="14" x="8" y="8" rx="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/></svg>';
  const SVG_DOWNLOAD = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" x2="12" y1="15" y2="3"/></svg>';
  const SVG_LINK = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" aria-hidden="true"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>';

  const KNOWN_CONFIGS = [
    'AP3000M-qmodem-next', 'AP3000M-modem-pro', 'AP3000M-qmodem',
    'H5000M-qmodem-next', 'H5000M-modem-pro', 'H5000M-qmodem',
    'X86-qmodem-next', 'X86-qmodem'
  ].sort((a, b) => b.length - a.length);

  let currentMirror = 'acg2';
  let currentDeviceFilter = 'all';
  let currentVariantFilter = 'all';
  let searchQuery = '';
  let sortMode = 'default';
  let allReleases = [];
  let cloudState = 'loading';
  let cloudErrorMsg = '';
  let isFetching = false;
  let hasLiveData = false;

  function $(id) { return document.getElementById(id); }

  function escapeHtml(str) {
    return String(str == null ? '' : str).replace(/[&<>"']/g, s => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[s]));
  }

  function parseAssetName(name) {
    for (const cfg of KNOWN_CONFIGS) {
      if (!name.startsWith(cfg + '-')) continue;
      const rest = name.slice(cfg.length + 1);
      const v27 = rest.match(/^([a-z0-9]+(?:-[a-z0-9]+)?)-(\d{2}\.\d{2}\.\d{2})-(.+)$/i);
      if (v27) {
        return {
          config: cfg,
          arch: v27[1],
          device: cfg.split('-')[0],
          variant: cfg.includes('modem-pro') ? 'modem-pro' : (cfg.includes('qmodem-next') ? 'next' : 'classic'),
          date: ('20' + v27[2]).replace(/\./g, '-'),
          slug: v27[3]
        };
      }
      const legacy = rest.match(/^(\d{8})-(.+)$/);
      if (legacy) {
        const d = legacy[1];
        return {
          config: cfg,
          arch: '',
          device: cfg.split('-')[0],
          variant: cfg.includes('modem-pro') ? 'modem-pro' : (cfg.includes('qmodem-next') ? 'next' : 'classic'),
          date: `${d.slice(0, 4)}-${d.slice(4, 6)}-${d.slice(6, 8)}`,
          slug: legacy[2]
        };
      }
    }
    return null;
  }

  function inferDevice(text) {
    const t = String(text || '').toUpperCase();
    if (t.includes('AP3000M')) return 'AP3000M';
    if (t.includes('X86')) return 'X86';
    return 'H5000M';
  }

  function inferVariant(text) {
    const t = String(text || '');
    if (t.includes('modem-pro')) return 'modem-pro';
    if (t.includes('qmodem-next')) return 'next';
    return 'classic';
  }

  function isFirmwareFile(name) {
    return /\.(bin|img\.gz|vmdk|iso|itb)$/i.test(name) && !/\.(sha256|md5)$/i.test(name);
  }

  function formatBytes(bytes, decimals = 1) {
    if (!bytes || bytes === 0) return '0 B';
    const k = 1024;
    const dm = decimals < 0 ? 0 : decimals;
    const sizes = ['B', 'KB', 'MB', 'GB'];
    const i = Math.min(sizes.length - 1, Math.floor(Math.log(bytes) / Math.log(k)));
    return `${parseFloat((bytes / Math.pow(k, i)).toFixed(dm))} ${sizes[i]}`;
  }

  function transformUrl(originalUrl) {
    if (!originalUrl) return RELEASES_PAGE;
    if (currentMirror === 'acg2') return `https://gh.acg2.mom/${originalUrl}`;
    if (currentMirror === 'ghproxy') return `https://ghproxy.net/${originalUrl}`;
    return originalUrl;
  }

  function variantLabelOf(v) {
    return v === 'modem-pro' ? 'Modem Pro' : (v === 'next' ? 'QModem Next' : '经典 QModem');
  }

  function parseShaMap(body) {
    const map = {};
    if (!body) return map;
    const re = /([0-9a-f]{64})\s+\*?([^\s`]+)/gi;
    let m;
    while ((m = re.exec(body)) !== null) {
      map[m[2]] = m[1].toLowerCase();
    }
    return map;
  }

  function describeExtraAsset(name) {
    if (name.endsWith('-combined-efi.img.gz')) return { format: 'UEFI', title: '磁盘镜像 · UEFI 引导（主推）' };
    if (name.endsWith('-combined.img.gz')) return { format: 'Legacy', title: '磁盘镜像 · Legacy BIOS' };
    if (name.endsWith('-combined-efi.vmdk')) return { format: 'VMDK', title: 'VMware 磁盘 · UEFI' };
    if (name.endsWith('-combined.vmdk')) return { format: 'VMDK', title: 'VMware 磁盘 · Legacy BIOS' };
    if (name.endsWith('-image-efi.iso')) return { format: 'ISO', title: '安装光盘 · UEFI' };
    if (name.endsWith('-image.iso')) return { format: 'ISO', title: '安装光盘 · Legacy BIOS' };
    if (name.endsWith('-sysupgrade.bin')) return { format: 'Sysupgrade', title: '系统升级包' };
    if (name.endsWith('-factory.bin')) return { format: 'Factory', title: '初始工厂刷写包' };
    return { format: '镜像', title: '其他固件格式' };
  }

  function parseReleases(data) {
    const parsed = [];
    data.forEach((rel, index) => {
      if (rel.draft) return;
      const tag = rel.tag_name || '';
      const assets = Array.isArray(rel.assets) ? rel.assets : [];
      const fwAssets = assets.filter(a => isFirmwareFile(a.name));
      if (fwAssets.length === 0) return;

      let info = null;
      for (const a of fwAssets) {
        info = parseAssetName(a.name);
        if (info) break;
      }

      const dev = info ? info.device : inferDevice(tag + ' ' + fwAssets[0].name);
      const variant = info ? info.variant : inferVariant(tag + ' ' + fwAssets[0].name);
      const variantLabel = variantLabelOf(variant);

      const primaryFile = dev === 'X86'
        ? (fwAssets.find(a => a.name.endsWith('-combined-efi.img.gz')) || fwAssets.find(a => a.name.endsWith('.img.gz')) || fwAssets[0])
        : (fwAssets.find(a => a.name.endsWith('-sysupgrade.bin')) || fwAssets[0]);

      const primary = primaryFile
        ? { name: primaryFile.name, size: primaryFile.size, download_url: primaryFile.browser_download_url }
        : null;

      const extras = [];
      fwAssets.forEach(a => {
        if (primary && a.name === primary.name) return;
        extras.push(Object.assign({ name: a.name, size: a.size, download_url: a.browser_download_url }, describeExtraAsset(a.name)));
      });

      const body = rel.body || '';
      const shaMap = parseShaMap(body);
      const branchMatch = body.match(/分支[：:]\s*([^\s]+)/);
      const commitMatch = body.match(/提交[：:]\s*([0-9a-f]{7,40})/i);
      const kernelMatch = body.match(/内核版本[：:]\s*([^\s]+)/);
      const branch = branchMatch ? branchMatch[1] : '';

      const primarySha = primary
        ? (shaMap[primary.name] || shaMap[primary.name.toLowerCase()] || '')
        : '';

      let desc;
      if (dev === 'H5000M') {
        desc = `Hiveton H5000M 5G CPE · Wi-Fi 7（160MHz）· ${variantLabel}${branch ? ` · 源码分支 ${branch}` : ''}`;
      } else if (dev === 'AP3000M') {
        desc = `AirPi AP3000M · Wi-Fi 6（160MHz）· ${variantLabel} · 空校准分区自动修复`;
      } else {
        desc = `x86_64 通用软路由 · ${variantLabel} · 默认主推 UEFI 镜像，可展开其余 5 种格式`;
      }

      parsed.push({
        uid: String(index),
        tag_name: tag,
        html_url: rel.html_url || `${RELEASES_PAGE}/tag/${encodeURIComponent(tag)}`,
        name: rel.name || tag,
        published_at: rel.published_at || rel.created_at || '',
        device: dev,
        variant,
        variantLabel,
        build_date: info ? info.date : '',
        config: info ? info.config : '',
        branch,
        commit: commitMatch ? commitMatch[1] : '',
        kernel: kernelMatch ? kernelMatch[1] : '',
        primary_sha: primarySha,
        sha_map: shaMap,
        description: desc,
        primary_asset: primary,
        extra_assets: extras
      });
    });

    return parsed.sort((a, b) => String(b.published_at || '').localeCompare(String(a.published_at || '')));
  }

  function getFilteredReleases() {
    const filtered = allReleases.filter(rel => {
      if (currentDeviceFilter !== 'all' && rel.device !== currentDeviceFilter) return false;
      if (currentVariantFilter !== 'all' && rel.variant !== currentVariantFilter) return false;
      if (searchQuery) {
        const extrasNames = (rel.extra_assets || []).map(x => x.name).join(' ');
        const hay = [rel.name, rel.tag_name, rel.config, rel.build_date, rel.device, rel.variant, rel.variantLabel, rel.branch, rel.kernel, rel.primary_asset ? rel.primary_asset.name : '', extrasNames].join(' ').toLowerCase();
        if (!hay.includes(searchQuery)) return false;
      }
      return true;
    });

    if (sortMode === 'date') {
      filtered.sort((a, b) => String(b.build_date || b.published_at).localeCompare(String(a.build_date || a.published_at)));
    } else if (sortMode === 'device') {
      filtered.sort((a, b) => a.device.localeCompare(b.device) || String(b.published_at).localeCompare(String(a.published_at)));
    }
    return filtered;
  }

  function renderReleases() {
    const container = $('releasesContainer');
    if (!container) return;

    if (cloudState === 'loading' && !hasLiveData) {
      $('resultCountText').textContent = '正在加载版本列表';
      container.innerHTML = `
        <div class="empty-state glass-card">
          <h3>正在从 GitHub 获取最新固件…</h3>
          <p>首次加载约需 1～2 秒；拉取完成前也可直接前往 Releases 页面。</p>
        </div>`;
      return;
    }

    if (cloudState === 'error' && allReleases.length === 0) {
      $('resultCountText').textContent = '云端同步失败';
      container.innerHTML = `
        <div class="empty-state glass-card">
          <h3>云端 Release 获取失败</h3>
          <p>${escapeHtml(cloudErrorMsg)} · 可重试或前往 GitHub Releases 页直接下载。</p>
          <div class="empty-actions">
            <button class="btn btn-primary btn-sm" type="button" data-action="retry-fetch">重新获取</button>
            <a href="${RELEASES_PAGE}" target="_blank" rel="noopener noreferrer" class="btn btn-secondary btn-sm">打开 GitHub Releases</a>
          </div>
        </div>`;
      return;
    }

    const filtered = getFilteredReleases();
    const fmtCount = (rel) => (rel.primary_asset ? 1 : 0) + rel.extra_assets.length;
    const totalFwFiles = filtered.reduce((acc, rel) => acc + fmtCount(rel), 0);
    $('resultCountText').textContent = `共 ${filtered.length} 个匹配版本 · ${totalFwFiles} 个固件产物（数据源共 ${allReleases.length} 个版本）`;

    if (filtered.length === 0) {
      container.innerHTML = `
        <div class="empty-state glass-card">
          <h3>未找到匹配的固件</h3>
          <p>当前筛选组合暂无产物（例如 Modem Pro 不提供 X86 版本），可重置筛选条件。</p>
          <div class="empty-actions">
            <button class="btn btn-primary btn-sm" type="button" data-action="reset-filters">重置全部筛选</button>
          </div>
        </div>`;
      return;
    }

    container.innerHTML = filtered.map(rel => {
      const badgeClass = rel.variant === 'modem-pro' ? 'fw-badge-pro' : (rel.variant === 'next' ? 'fw-badge-next' : 'fw-badge-classic');
      const primary = rel.primary_asset;
      const dlUrl = primary ? transformUrl(primary.download_url) : rel.html_url;
      const extras = rel.extra_assets || [];
      const deviceTitle = rel.device === 'AP3000M' ? 'AirPi AP3000M' : (rel.device === 'X86' ? 'x86_64 通用平台' : 'Hiveton H5000M');
      const shaHex = rel.primary_sha || (primary && rel.sha_map[primary.name]) || '';
      const shortSha = shaHex ? shaHex.slice(0, 12) + '…' : '';
      const extrasId = `extraAssets-${rel.uid}`;

      return `
        <article class="fw-card glass-card glass-card-interactive">
          <div class="fw-header">
            <div class="fw-device-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="var(--primary)" stroke-width="2.2" aria-hidden="true"><rect width="20" height="8" x="2" y="14" rx="2"/><path d="M6 18h.01M10 18h.01M15 10v4"/></svg>
              <span>${escapeHtml(deviceTitle)}</span>
            </div>
            <a href="${escapeHtml(rel.html_url)}" target="_blank" rel="noopener noreferrer" class="fw-tag-link" title="查看该版本完整 Release 说明">${escapeHtml(rel.tag_name)} ↗</a>
          </div>

          <div class="fw-badge-row">
            <span class="fw-badge ${badgeClass}">${escapeHtml(rel.variantLabel)}</span>
            ${rel.branch ? `<span class="fw-badge fw-badge-src">${escapeHtml(rel.branch)} 分支</span>` : ''}
            ${rel.kernel ? `<span class="fw-badge fw-badge-neutral">内核 ${escapeHtml(rel.kernel)}</span>` : ''}
          </div>

          ${primary ? `
            <div class="fw-filename-box">
              <span class="fw-filename-text" title="${escapeHtml(primary.name)}">${escapeHtml(primary.name)}</span>
              <button class="copy-btn" type="button" data-copy="${escapeHtml(primary.name)}" data-copy-label="文件名" title="复制文件名" aria-label="复制文件名">${SVG_COPY}</button>
            </div>
          ` : ''}

          <p class="fw-desc-text">${escapeHtml(rel.description)}</p>

          <div class="fw-meta-row">
            ${primary ? `<span>大小 <strong>${formatBytes(primary.size)}</strong></span>` : ''}
            ${rel.build_date ? `<span>编译 <strong>${escapeHtml(rel.build_date)}</strong></span>` : ''}
            ${rel.commit ? `<span>提交 <strong>${escapeHtml(rel.commit)}</strong></span>` : ''}
            ${shortSha ? `<span>SHA256 <strong title="${escapeHtml(shaHex)}">${escapeHtml(shortSha)}</strong></span>` : ''}
          </div>

          <div class="fw-actions">
            <a href="${escapeHtml(dlUrl)}" class="btn btn-primary btn-sm" target="_blank" rel="noopener noreferrer" download>
              ${SVG_DOWNLOAD} ${primary ? '下载主固件' : '前往 Release'}
            </a>
            ${primary ? `
              <button class="btn btn-secondary btn-icon" type="button" data-action="copy-link" data-uid="${rel.uid}" title="复制主固件加速直链" aria-label="复制主固件下载直链">${SVG_LINK}</button>
            ` : ''}
            ${shaHex ? `
              <button class="btn btn-secondary btn-xs" type="button" data-action="copy-sha" data-uid="${rel.uid}" title="复制主固件 SHA256 校验值">SHA256</button>
            ` : ''}
            ${extras.length > 0 ? `
              <button class="btn btn-secondary btn-xs" type="button" data-action="toggle-extra" data-target="${extrasId}" aria-expanded="false" aria-controls="${extrasId}">其余格式 (${extras.length})</button>
            ` : ''}
          </div>

          ${extras.length > 0 ? `
            <div class="extra-assets-list" id="${extrasId}">
              ${extras.map(ex => {
                const exUrl = transformUrl(ex.download_url);
                const exSha = rel.sha_map[ex.name] || '';
                return `
                  <div class="extra-asset-row">
                    <div class="extra-asset-info">
                      <div class="extra-title-line"><span class="fw-badge fw-badge-neutral">${escapeHtml(ex.format)}</span><span>${escapeHtml(ex.title)}</span></div>
                      <div class="extra-file-line" title="${escapeHtml(ex.name)}">${escapeHtml(ex.name)} · ${formatBytes(ex.size)}</div>
                    </div>
                    <div class="extra-btns">
                      ${exSha ? `<button class="btn btn-secondary btn-xs" type="button" data-action="copy-text" data-value="${escapeHtml(exSha)}" data-label="SHA256 校验值" title="复制该文件 SHA256">校验</button>` : ''}
                      <a href="${escapeHtml(exUrl)}" class="btn btn-secondary btn-xs" target="_blank" rel="noopener noreferrer" download>下载</a>
                    </div>
                  </div>
                `;
              }).join('')}
            </div>
          ` : ''}
        </article>
      `;
    }).join('');

    // Expose lookup map for copy-link / copy-sha by uid.
    container._lookup = new Map(filtered.map(rel => [rel.uid, rel]));
  }

  function setStatus(text, mode) {
    const statusEl = $('releaseStatusText');
    const dot = $('releasePulseDot');
    if (statusEl) statusEl.textContent = text;
    if (dot) {
      dot.classList.toggle('is-loading', mode === 'loading');
      dot.classList.toggle('is-fallback', mode === 'fallback');
    }
  }

  function saveCache(items) {
    try {
      sessionStorage.setItem(CACHE_KEY, JSON.stringify({ ts: Date.now(), items }));
    } catch {
      // Ignore quota or privacy mode errors.
    }
  }

  function loadCache() {
    try {
      const raw = sessionStorage.getItem(CACHE_KEY);
      if (!raw) return false;
      const cached = JSON.parse(raw);
      if (!cached || !Array.isArray(cached.items) || Date.now() - cached.ts > CACHE_TTL_MS * 4) return false;
      allReleases = cached.items;
      hasLiveData = true;
      cloudState = 'ok';
      return true;
    } catch {
      return false;
    }
  }

  async function fetchLiveReleases(forceRefresh = false) {
    if (isFetching) return;
    isFetching = true;

    const refreshBtn = $('refreshBtn');
    const btnText = $('refreshBtnText');
    if (refreshBtn) refreshBtn.disabled = true;
    if (refreshBtn) refreshBtn.classList.add('is-spinning');
    if (btnText) btnText.textContent = '正在同步...';
    if (!hasLiveData) {
      cloudState = 'loading';
      renderReleases();
    }
    setStatus(forceRefresh ? '正在强制同步 GitHub Releases...' : '正在同步 GitHub Releases...', 'loading');

    try {
      const response = await fetch(API_URL, {
        headers: { Accept: 'application/vnd.github+json' },
        cache: forceRefresh ? 'reload' : 'default'
      });
      if (!response.ok) throw new Error(`GitHub API 返回 HTTP ${response.status}`);
      const data = await response.json();
      if (!Array.isArray(data)) throw new Error('GitHub API 返回数据格式异常');

      const parsed = parseReleases(data);
      if (parsed.length === 0) throw new Error('暂无可识别的固件 Release');

      allReleases = parsed;
      hasLiveData = true;
      cloudState = 'ok';
      saveCache(parsed);
      setStatus(`已同步 ${parsed.length} 个云端 Release`, 'ok');
      renderReleases();
    } catch (err) {
      console.warn('云端 Release 获取失败:', err);
      if (hasLiveData && allReleases.length > 0) {
        cloudState = 'ok';
        setStatus('实时刷新失败，已保留当前可用固件列表（可稍后重试）', 'fallback');
        renderReleases();
      } else {
        cloudState = 'error';
        cloudErrorMsg = (err && err.message) ? err.message : '未知网络错误';
        setStatus('云端 Release 获取失败', 'fallback');
        renderReleases();
      }
    } finally {
      isFetching = false;
      if (refreshBtn) {
        refreshBtn.disabled = false;
        refreshBtn.classList.remove('is-spinning');
      }
      if (btnText) btnText.textContent = '刷新云端 Release';
    }
  }

  function syncFilterChips() {
    document.querySelectorAll('.chip[data-device]').forEach(c => {
      const active = c.getAttribute('data-device') === currentDeviceFilter;
      c.classList.toggle('active', active);
      c.setAttribute('aria-pressed', active ? 'true' : 'false');
    });
    document.querySelectorAll('.chip[data-variant]').forEach(c => {
      const active = c.getAttribute('data-variant') === currentVariantFilter;
      c.classList.toggle('active', active);
      c.setAttribute('aria-pressed', active ? 'true' : 'false');
    });
  }

  function resetFilters() {
    currentDeviceFilter = 'all';
    currentVariantFilter = 'all';
    searchQuery = '';
    sortMode = 'default';
    const input = $('searchInput');
    if (input) input.value = '';
    const wrap = $('searchBoxWrap');
    if (wrap) wrap.classList.remove('has-value');
    const sort = $('sortSelect');
    if (sort) sort.value = 'default';
    syncFilterChips();
    renderReleases();
  }

  function toggleExtraById(targetId) {
    const el = $(targetId);
    if (!el) return;
    const open = el.classList.toggle('open');
    const btn = document.querySelector(`[data-action="toggle-extra"][data-target="${targetId}"]`);
    if (btn) {
      btn.setAttribute('aria-expanded', open ? 'true' : 'false');
      btn.textContent = open
        ? btn.textContent.replace('其余格式', '收起格式')
        : btn.textContent.replace('收起格式', '其余格式');
    }
  }

  window.appFetchReleases = function () { return fetchLiveReleases(true); };
  window.appToggleExtra = function (key) {
    toggleExtraById(`extraAssets-${key}`);
  };

  document.addEventListener('DOMContentLoaded', () => {
    initHeaderAndNav();
    initWallpaperControls();

    document.querySelectorAll('.chip[data-device]').forEach(chip => {
      chip.addEventListener('click', () => {
        currentDeviceFilter = chip.getAttribute('data-device') || 'all';
        syncFilterChips();
        renderReleases();
      });
    });
    document.querySelectorAll('.chip[data-variant]').forEach(chip => {
      chip.addEventListener('click', () => {
        currentVariantFilter = chip.getAttribute('data-variant') || 'all';
        syncFilterChips();
        renderReleases();
      });
    });

    const searchInput = $('searchInput');
    if (searchInput) {
      searchInput.addEventListener('input', e => {
        searchQuery = e.target.value.trim().toLowerCase();
        const wrap = $('searchBoxWrap');
        if (wrap) wrap.classList.toggle('has-value', !!e.target.value);
        renderReleases();
      });
    }
    const clearBtn = $('clearSearchBtn');
    if (clearBtn) clearBtn.addEventListener('click', () => {
      searchQuery = '';
      if (searchInput) { searchInput.value = ''; searchInput.focus(); }
      const wrap = $('searchBoxWrap');
      if (wrap) wrap.classList.remove('has-value');
      renderReleases();
    });

    const resetBtn = $('resetFilterBtn');
    if (resetBtn) resetBtn.addEventListener('click', resetFilters);
    const sortSelect = $('sortSelect');
    if (sortSelect) sortSelect.addEventListener('change', e => {
      sortMode = e.target.value;
      renderReleases();
    });

    const refreshBtn = $('refreshBtn');
    if (refreshBtn) refreshBtn.addEventListener('click', () => fetchLiveReleases(true));

    const mirrorSelector = $('mirrorSelector');
    if (mirrorSelector) mirrorSelector.addEventListener('click', e => {
      const btn = e.target.closest('.segment-btn');
      if (!btn) return;
      mirrorSelector.querySelectorAll('.segment-btn').forEach(b => b.classList.toggle('active', b === btn));
      currentMirror = btn.getAttribute('data-mirror') || 'acg2';
      renderReleases();
      showToast(`已切换下载源：${btn.textContent.trim()}`);
    });

    document.querySelectorAll('[data-filter-jump-device]').forEach(btn => {
      btn.addEventListener('click', () => {
        currentDeviceFilter = btn.getAttribute('data-filter-jump-device') || 'all';
        syncFilterChips();
        renderReleases();
        const sec = $('downloads');
        if (sec) sec.scrollIntoView({ behavior: smoothScrollBehavior(), block: 'start' });
      });
    });

    const container = $('releasesContainer');
    if (container) container.addEventListener('click', e => {
      const btn = e.target.closest('[data-action]');
      if (!btn) return;
      const action = btn.getAttribute('data-action');
      if (action === 'retry-fetch') fetchLiveReleases(true);
      else if (action === 'reset-filters') resetFilters();
      else if (action === 'toggle-extra') toggleExtraById(btn.getAttribute('data-target'));
      else if (action === 'copy-link') {
        const uid = btn.getAttribute('data-uid');
        const rel = allReleases.find(r => r.uid === uid);
        if (rel && rel.primary_asset) copyText(transformUrl(rel.primary_asset.download_url), '下载加速直链');
      } else if (action === 'copy-sha') {
        const uid = btn.getAttribute('data-uid');
        const rel = allReleases.find(r => r.uid === uid);
        if (rel && rel.primary_sha) copyText(rel.primary_sha, ' SHA256 校验值');
      } else if (action === 'copy-text') {
        copyText(btn.getAttribute('data-value') || '', btn.getAttribute('data-label') || '内容');
      }
    });

    const hadCache = loadCache();
    if (hadCache) renderReleases();
    fetchLiveReleases(false);
  });
})();
