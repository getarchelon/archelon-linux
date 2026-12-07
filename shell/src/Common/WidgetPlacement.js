.pragma library

function luminance(red, green, blue) {
    const linear = value => value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue);
}

// Desktop widgets' column: down the right of the screen, below the bar, cards a gap apart;
// when a column is full, the next one to its left.
var COLUMN = {
    margin: 32,
    top: 64,
    gap: 16
};

// The first free spot for a w x h widget, in pixels, given the widgets already placed
// (rects: {x, y, w, h}). Only the top and the spot just below each widget can be the
// highest free y, so those are the only ones tried, and the gaps come out exact.
function columnSpot(screenWidth, screenHeight, w, h, rects) {
    const margin = COLUMN.margin, top = COLUMN.top, gap = COLUMN.gap;
    const slack = 0.5;   // fractions read back from settings are a hair off whole pixels
    const clear = (x, y) => rects.every(r => x + w + gap <= r.x + slack || r.x + r.w + gap <= x + slack || y + h + gap <= r.y + slack || r.y + r.h + gap <= y + slack);
    const ys = [top].concat(rects.map(r => r.y + r.h + gap)).filter(y => y >= top).sort((a, b) => a - b);
    for (let x = screenWidth - margin - w; x >= margin; x -= w + gap) {
        for (const y of ys) {
            if (y + h > screenHeight - margin)
                break;
            if (clear(x, y))
                return {
                    x,
                    y
                };
        }
    }
    return {
        x: screenWidth - margin - w,
        y: top
    };
}

// columnSpot, after first placing the unplaced widgets that come before this one in the
// list (pending: their sizes, in list order). Widgets load in no fixed order, so this
// keeps a fresh set in list order down the column whichever loads first.
function columnSpotInOrder(screenWidth, screenHeight, w, h, rects, pending) {
    const taken = rects.slice();
    for (const p of pending) {
        const spot = columnSpot(screenWidth, screenHeight, p.w, p.h, taken);
        taken.push({
            x: spot.x,
            y: spot.y,
            w: p.w,
            h: p.h
        });
    }
    return columnSpot(screenWidth, screenHeight, w, h, taken);
}

function intersects(a, b) {
    return a.x < b.x + b.width && a.x + a.width > b.x && a.y < b.y + b.height && a.y + a.height > b.y;
}

function candidates(width, height, blockWidth, blockHeight, inset, obstacles) {
    const right = width - inset - blockWidth;
    const bottom = height - inset - blockHeight;
    if (right < inset || bottom < inset)
        return [];
    const result = [];
    for (const y of [inset, (height - blockHeight) / 2, bottom]) {
        for (const x of [(width - blockWidth) / 2, inset, right]) {
            const rect = {
                x,
                y,
                width: blockWidth,
                height: blockHeight
            };
            if (!obstacles.some(obstacle => intersects(rect, obstacle)))
                result.push(rect);
        }
    }
    return result;
}

function choose(luma, sampleWidth, sampleHeight, width, height, choices, foregrounds) {
    if (!choices.length || !foregrounds.length || !luma.length || width <= 0 || height <= 0)
        return null;
    let best = null;
    let bestScore = -Infinity;
    for (const rect of choices) {
        const left = Math.max(0, Math.floor(rect.x * sampleWidth / width));
        const top = Math.max(0, Math.floor(rect.y * sampleHeight / height));
        const right = Math.min(sampleWidth, Math.ceil((rect.x + rect.width) * sampleWidth / width));
        const bottom = Math.min(sampleHeight, Math.ceil((rect.y + rect.height) * sampleHeight / height));
        const contrasts = [];
        let edges = 0;
        for (let y = top; y < bottom; y++) {
            for (let x = left; x < right; x++) {
                const value = luma[y * sampleWidth + x];
                contrasts.push(Math.min(...foregrounds.map(foreground => (Math.max(value, foreground) + 0.05) / (Math.min(value, foreground) + 0.05))));
                if (x > left)
                    edges += Math.abs(value - luma[y * sampleWidth + x - 1]);
                if (y > top)
                    edges += Math.abs(value - luma[(y - 1) * sampleWidth + x]);
            }
        }
        if (!contrasts.length)
            continue;
        contrasts.sort((a, b) => a - b);
        const score = contrasts[Math.floor(contrasts.length / 10)] - edges / contrasts.length * 4;
        if (score <= bestScore)
            continue;
        bestScore = score;
        best = rect;
    }
    return best;
}
