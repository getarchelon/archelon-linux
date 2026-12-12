// Privacy & Security › Security check: archelon-security in one card. All good, or each
// thing to look at with what fixes it; the full list opens in a terminal.
ToolCard {
    status: ["archelon-security", "--json"]
    parse: text => {
        const rows = JSON.parse(text);
        const todo = rows.filter(r => r.state === "warn");
        if (!todo.length)
            return { state: "on", title: "All good", lines: [rows.filter(r => r.state === "ok").map(r => r.name).join(" · ")] };
        return { state: "warn", title: todo.length === 1 ? "1 thing to look at" : todo.length + " things to look at",
                 lines: todo.map(r => r.name + ": " + r.detail) };
    }
    actions: [
        { label: "Show the full check", run: ["archelon-security"], terminal: true },
        { label: "Update now", run: ["archelon-update"], terminal: true, show: s => (s.lines || []).some(l => /^Updates:|archelon-update/.test(l)) }
    ]
}
