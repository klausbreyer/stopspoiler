const domain = location.hash.slice(1);
if (/^[a-z0-9.-]+$/.test(domain)) {
    document.getElementById("domain").textContent = domain;
    const link = new URL("stopspoiler://release");
    link.searchParams.set("domain", domain);
    document.getElementById("release").href = link.href;
}
