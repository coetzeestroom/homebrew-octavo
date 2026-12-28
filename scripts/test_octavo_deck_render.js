const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

class Element {
  constructor(tag) {
    this.tag = tag;
    this.children = [];
    this.textContent = "";
    this.value = "";
    this.style = {};
    this.classList = { add() {}, remove() {} };
  }
  appendChild(child) { this.children.push(child); return child; }
  append(...children) { this.children.push(...children); }
  replaceChildren(...children) { this.children = children; }
  addEventListener() {}
}

const fixtures = [
  { id: "backend", title: "Backend", port: 6768, service: "backend", open: false },
  { id: "web", title: "Web", port: 8080, service: "web", url: "http://127.0.0.1:8080/" },
];
const elements = new Map();
const document = {
  getElementById(id) {
    if (!elements.has(id)) elements.set(id, new Element("div"));
    return elements.get(id);
  },
  createElement: (tag) => new Element(tag),
  createTextNode: (text) => Object.assign(new Element("#text"), { textContent: text }),
  addEventListener() {},
};
const formula = fs.readFileSync(path.join(__dirname, "../Formula/octavo-deck.rb"), "utf8");
const match = formula.match(/<script>\s*([\s\S]*?)\s*<\/script>/);
assert.ok(match, "Deck script not found");
const context = {
  document,
  fetch: async (url) => ({
    ok: true,
    json: async () => url === "/api/apps" ? { apps: fixtures, prefix: "/test" } : {},
  }),
  setInterval() {},
  setTimeout() {},
  clearTimeout() {},
};
vm.runInNewContext(match[1], context, { timeout: 1000 });

setImmediate(() => {
  const cards = elements.get("grid").children;
  assert.equal(cards.length, 2);
  const [backend, web] = cards;
  const backendTitle = backend.children[0].children.find((node) => node.tag === "h2");
  const webTitle = web.children[0].children.find((node) => node.tag === "h2");
  const backendActions = backend.children.find((node) => node.className === "actions");
  const webActions = web.children.find((node) => node.className === "actions");
  assert.equal(backendTitle.textContent, "Backend");
  assert.equal(backendTitle.children.length, 0);
  assert.deepEqual(backendActions.children.map((node) => node.textContent), ["Start", "Stop", "Restart", "Logs"]);
  assert.equal(webTitle.children[0].href, "http://127.0.0.1:8080/");
  assert.equal(webActions.children[0].textContent, "Open ↗");
  console.log("Deck renders headless and web service cards correctly");
});
