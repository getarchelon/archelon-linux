pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

Singleton {
    readonly property string home: fromUrl(StandardPaths.writableLocation(StandardPaths.HomeLocation))
    // This machine's name, as the kernel has it (what hostname and GTK report), lower case.
    readonly property FileView _hostFile: FileView {
        path: "/proc/sys/kernel/hostname"
        blockLoading: true
        printErrors: false
    }
    readonly property string hostName: (_hostFile.text() || "").trim().toLowerCase()

    function toFileUrl(path) {
        if (!path)
            return "";
        return "file://" + path.split("/").map(segment => encodeURIComponent(segment)).join("/");
    }

    function fromUrl(value) {
        const text = String(value ?? "");
        if (!text.startsWith("file://"))
            return text;
        // file:///path, or file://HOST/path where HOST is localhost or this machine's name
        // (some apps and older drag sources name it). Another host isn't a file here, and a
        // URI that decodes to a NUL or to something relative is no path at all.
        let rest = text.substring(7);
        const slash = rest.indexOf("/");
        if (slash < 0)
            return "";
        const host = rest.substring(0, slash).toLowerCase();
        if (host !== "" && host !== "localhost" && host !== hostName)
            return "";
        rest = rest.substring(slash);
        let path;
        try {
            path = decodeURIComponent(rest);
        } catch (e) {
            path = rest;
        }
        return path.indexOf("\0") >= 0 ? "" : path;
    }

    function expandTilde(path) {
        if (path === "~")
            return home;
        if (path.startsWith("~/"))
            return home + path.substring(1);
        return path;
    }

    function parentOf(path) {
        if (path === "" || path === "/")
            return "";
        const cut = path.lastIndexOf("/");
        return cut <= 0 ? "/" : path.substring(0, cut);
    }

    function baseName(path) {
        return path.substring(path.lastIndexOf("/") + 1);
    }

    function join(directory, name) {
        return directory === "/" ? "/" + name : directory + "/" + name;
    }

    function normalize(path) {
        const absolute = expandTilde(fromUrl(path).trim());
        if (!absolute.startsWith("/"))
            return "";
        const parts = [];
        for (const part of absolute.split("/")) {
            switch (part) {
            case "":
            case ".":
                break;
            case "..":
                parts.pop();
                break;
            default:
                parts.push(part);
            }
        }
        return "/" + parts.join("/");
    }
}
