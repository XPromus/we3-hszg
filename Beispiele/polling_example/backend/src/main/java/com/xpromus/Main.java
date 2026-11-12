package com.xpromus;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicReference;

/**
 * HTTP server demonstrating short polling vs. long polling.
 *
 * Endpoints:
 *   GET  /api/state              short polling: answers immediately with the current state
 *   GET  /api/longpoll?since=N   long polling: holds the request until the state version
 *                                is newer than N, or until the timeout (25s) expires
 *   POST /api/update             body: {"message": "..."} — changes the state and
 *                                wakes up all pending long-poll requests
 *
 * Run it with: ./gradlew run
 */
public class Main {

    static final int PORT = 8888;
    static final long LONG_POLL_TIMEOUT_MS = 25_000;

    /** Immutable snapshot of the server state; replaced on every update. */
    record State(long version, String message, long updatedAt) {
        String toJson() {
            return "{\"version\":" + version
                    + ",\"message\":\"" + escape(message) + "\""
                    + ",\"updatedAt\":" + updatedAt + "}";
        }
    }

    static final AtomicReference<State> STATE =
            new AtomicReference<>(new State(0, "initial", System.currentTimeMillis()));

    /** Long-poll requests wait on this lock; an update calls notifyAll(). */
    static final Object LOCK = new Object();

    public static void main(String[] args) throws IOException {
        HttpServer server = HttpServer.create(new InetSocketAddress(PORT), 0);
        // A cached thread pool so that blocked long-poll requests don't starve other clients
        server.setExecutor(Executors.newCachedThreadPool());

        server.createContext("/api/state", Main::handleState);
        server.createContext("/api/longpoll", Main::handleLongPoll);
        server.createContext("/api/update", Main::handleUpdate);

        server.start();
        System.out.println("Polling server started on http://localhost:" + PORT);
        System.out.println("  GET  /api/state            (short polling)");
        System.out.println("  GET  /api/longpoll?since=0 (long polling, timeout " + LONG_POLL_TIMEOUT_MS / 1000 + "s)");
        System.out.println("  POST /api/update           (change the state)");
    }

    /** Short polling: respond right away with the current state. */
    static void handleState(HttpExchange ex) throws IOException {
        State s = STATE.get();
        System.out.println("[short poll] -> version " + s.version());
        sendJson(ex, 200, s.toJson());
    }

    /**
     * Long polling: block this handler thread until the state version becomes
     * newer than "since" (an update happened) or the timeout expires.
     */
    static void handleLongPoll(HttpExchange ex) throws IOException {
        long since = parseSince(ex.getRequestURI().getRawQuery());
        long deadline = System.currentTimeMillis() + LONG_POLL_TIMEOUT_MS;

        synchronized (LOCK) {
            while (STATE.get().version() <= since) {
                long remaining = deadline - System.currentTimeMillis();
                if (remaining <= 0) break;
                try {
                    LOCK.wait(remaining); // released early by notifyAll() on update
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    break;
                }
            }
        }

        State s = STATE.get();
        boolean timedOut = s.version() <= since;
        System.out.println("[long poll] since=" + since + " -> version " + s.version()
                + (timedOut ? " (timeout)" : " (update)"));
        sendJson(ex, 200, "{\"version\":" + s.version()
                + ",\"message\":\"" + escape(s.message()) + "\""
                + ",\"updatedAt\":" + s.updatedAt()
                + ",\"timeout\":" + timedOut + "}");
    }

    /** Change the state and wake up every pending long-poll request. */
    static void handleUpdate(HttpExchange ex) throws IOException {
        if (!"POST".equalsIgnoreCase(ex.getRequestMethod())) {
            sendJson(ex, 405, "{\"error\":\"use POST\"}");
            return;
        }
        String body = new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        String message = extractMessage(body);

        State next = new State(STATE.get().version() + 1, message, System.currentTimeMillis());
        STATE.set(next);
        synchronized (LOCK) {
            LOCK.notifyAll(); // wake all long-poll handlers
        }
        System.out.println("[update] -> version " + next.version() + " message=\"" + message + "\"");
        sendJson(ex, 200, next.toJson());
    }

    static long parseSince(String query) {
        if (query != null) {
            for (String param : query.split("&")) {
                String[] kv = param.split("=", 2);
                if (kv.length == 2 && kv[0].equals("since")) {
                    try {
                        return Long.parseLong(kv[1]);
                    } catch (NumberFormatException ignored) {
                    }
                }
            }
        }
        return 0;
    }

    /** Minimal JSON string extraction: reads "message", falls back to the raw body. */
    static String extractMessage(String body) {
        String marker = "\"message\"";
        int i = body.indexOf(marker);
        if (i < 0) return body.isBlank() ? "update" : body.trim();
        int colon = body.indexOf(':', i + marker.length());
        int open = body.indexOf('"', colon + 1);
        int close = body.indexOf('"', open + 1);
        if (colon < 0 || open < 0 || close < 0) return body.trim();
        return body.substring(open + 1, close);
    }

    static String escape(String s) {
        return s.replace("\\", "\\\\").replace("\"", "\\\"");
    }

    static void sendJson(HttpExchange ex, int status, String json) throws IOException {
        // CORS: let the Vite dev server (different port) call this API directly
        ex.getResponseHeaders().set("Access-Control-Allow-Origin", "*");
        ex.getResponseHeaders().set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
        ex.getResponseHeaders().set("Access-Control-Allow-Headers", "Content-Type");
        ex.getResponseHeaders().set("Content-Type", "application/json");
        if ("OPTIONS".equalsIgnoreCase(ex.getRequestMethod())) {
            ex.sendResponseHeaders(204, -1);
            return;
        }
        byte[] bytes = json.getBytes(StandardCharsets.UTF_8);
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream os = ex.getResponseBody()) {
            os.write(bytes);
        }
    }
}
