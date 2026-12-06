// The content blocker enforces protection even if this extension has no site access.
const pending = new Map();

async function showReleasePage({ tabId, frameId, url }) {
    if (frameId !== 0) return;
    const visit = Symbol();
    pending.set(tabId, visit);
    try {
        const target = new URL(url);
        if (!["http:", "https:"].includes(target.protocol)) return;
        const domains = await browser.runtime.sendNativeMessage("de.klausbreyer.stopspoiler", {});
        const protectedHost = domains.some(domain =>
            target.hostname === domain || target.hostname.endsWith("." + domain));
        if (protectedHost && pending.get(tabId) === visit) {
            const page = browser.runtime.getURL("blocked.html");
            await browser.tabs.update(tabId, { url: page + "#" + encodeURIComponent(target.hostname) });
        }
    } catch {
        // Missing site access or an unavailable snapshot leaves the content blocker in charge.
    } finally {
        if (pending.get(tabId) === visit) pending.delete(tabId);
    }
}

browser.webNavigation.onBeforeNavigate.addListener(showReleasePage);
browser.webNavigation.onErrorOccurred.addListener(showReleasePage);
