package io.github.enscrypted.scs.xreal;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.net.Uri;
import android.os.Build;
import android.util.Log;

import java.net.Inet4Address;
import java.net.InetAddress;

/**
 * Binds this app's process to the XREAL glasses' USB-Ethernet network before the XREAL SDK starts.
 *
 * <p>On Android 17 an app can no longer bind a socket to an interface ({@code SO_BINDTODEVICE} fails
 * with "Operation not permitted"), so the XREAL SDK's connection to the glasses (169.254.2.1 on the
 * glasses link, normally {@code eth0}) leaves over the default network instead, and the SDK session
 * fails to start. {@link ConnectivityManager#bindProcessToNetwork} still works for apps, so this
 * provider binds the process to the glasses network.
 *
 * <p>It is a ContentProvider because providers are created before {@code Application.onCreate},
 * Unity and the XR loader. Its {@code initOrder} in the manifest is higher than the XREAL SDK's own
 * providers, so it runs first. It only ever binds to the glasses network (an IPv4 address in
 * 169.254.2.0/24, or the interface {@code eth0} when it carries no routable IPv4 address), rebinds
 * when that network appears or changes, and unbinds when it goes away. While bound, all of this
 * process's network traffic uses the glasses link; SCS is an offline app, so it needs no other
 * network.
 *
 * <p>Needs only ACCESS_NETWORK_STATE (getAllNetworks, registerNetworkCallback).
 * bindProcessToNetwork needs no permission. Serves no data.
 */
public final class GlassesNetworkBinder extends ContentProvider {
    static final String TAG = "SCS.NetBind";

    private static final String GLASSES_INTERFACE = "eth0";
    // 169.254.2.0/24: the glasses' link-local subnet (the glasses are 169.254.2.1).
    private static final int GLASSES_SUBNET_A = 169;
    private static final int GLASSES_SUBNET_B = 254;
    private static final int GLASSES_SUBNET_C = 2;

    private static final Object LOCK = new Object();
    private static ConnectivityManager sConnectivity;
    private static Network sBound;
    private static boolean sStarted;
    // Held for the life of the process so the callback is never collected.
    private static ConnectivityManager.NetworkCallback sCallback;

    @Override
    public boolean onCreate() {
        start(getContext());
        return true;
    }

    private static void start(Context context) {
        synchronized (LOCK) {
            if (sStarted) {
                return;
            }
            sStarted = true;
        }
        Log.i(TAG, "start: sdk=" + Build.VERSION.SDK_INT);
        if (context == null) {
            Log.e(TAG, "start: no Context; not binding");
            return;
        }
        ConnectivityManager cm =
                (ConnectivityManager) context.getApplicationContext().getSystemService(Context.CONNECTIVITY_SERVICE);
        if (cm == null) {
            Log.e(TAG, "start: no ConnectivityManager; not binding");
            return;
        }
        synchronized (LOCK) {
            sConnectivity = cm;
        }
        try {
            rescan("start");
            sCallback = new GlassesCallback();
            cm.registerNetworkCallback(buildAnyNetworkRequest(), sCallback);
            Log.i(TAG, "start: network callback registered");
        } catch (RuntimeException e) {
            Log.e(TAG, "start failed", e);
        }
    }

    /** Matches every network, including link-local ones without INTERNET such as the glasses link. */
    private static NetworkRequest buildAnyNetworkRequest() {
        NetworkRequest.Builder builder = new NetworkRequest.Builder();
        if (Build.VERSION.SDK_INT >= 31) {
            builder.clearCapabilities();
        } else {
            builder.removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET);
            builder.removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_RESTRICTED);
            builder.removeCapability(NetworkCapabilities.NET_CAPABILITY_TRUSTED);
            builder.removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN);
        }
        return builder.build();
    }

    private static final class GlassesCallback extends ConnectivityManager.NetworkCallback {
        @Override
        public void onAvailable(Network network) {
            LinkProperties lp = linkProperties(network);
            if (isGlassesNetwork(lp)) {
                Log.i(TAG, "onAvailable: glasses network " + network + " " + describe(lp));
                bindIfNew(network, "onAvailable");
            }
        }

        @Override
        public void onLinkPropertiesChanged(Network network, LinkProperties lp) {
            if (isGlassesNetwork(lp)) {
                bindIfNew(network, "onLinkPropertiesChanged");
            } else if (isBound(network)) {
                Log.i(TAG, "bound network " + network + " no longer looks like the glasses link");
                unbind("onLinkPropertiesChanged");
                rescan("onLinkPropertiesChanged");
            }
        }

        @Override
        public void onLost(Network network) {
            if (isBound(network)) {
                Log.i(TAG, "onLost: bound network " + network + " is gone");
                unbind("onLost");
                rescan("onLost");
            }
        }
    }

    private static LinkProperties linkProperties(Network network) {
        ConnectivityManager cm;
        synchronized (LOCK) {
            cm = sConnectivity;
        }
        if (cm == null || network == null) {
            return null;
        }
        try {
            return cm.getLinkProperties(network);
        } catch (RuntimeException e) {
            return null;
        }
    }

    private static boolean isGlassesSubnet(InetAddress address) {
        if (!(address instanceof Inet4Address)) {
            return false;
        }
        byte[] b = address.getAddress();
        return (b[0] & 0xff) == GLASSES_SUBNET_A
                && (b[1] & 0xff) == GLASSES_SUBNET_B
                && (b[2] & 0xff) == GLASSES_SUBNET_C;
    }

    /** Has an IPv4 address in 169.254.2.0/24. */
    private static boolean hasGlassesAddress(LinkProperties lp) {
        if (lp == null) {
            return false;
        }
        for (LinkAddress la : lp.getLinkAddresses()) {
            if (isGlassesSubnet(la.getAddress())) {
                return true;
            }
        }
        return false;
    }

    /** Has an IPv4 address outside 169.254.0.0/16, i.e. a routable LAN or WAN address. */
    private static boolean hasRoutableIpv4(LinkProperties lp) {
        for (LinkAddress la : lp.getLinkAddresses()) {
            InetAddress a = la.getAddress();
            if (a instanceof Inet4Address && !a.isLinkLocalAddress()) {
                return true;
            }
        }
        return false;
    }

    /**
     * The glasses link: an IPv4 address in 169.254.2.0/24, or the interface eth0 while it has no
     * routable IPv4 address (an eth0 that is a real wired LAN is never bound).
     */
    static boolean isGlassesNetwork(LinkProperties lp) {
        if (lp == null) {
            return false;
        }
        if (hasGlassesAddress(lp)) {
            return true;
        }
        return GLASSES_INTERFACE.equals(lp.getInterfaceName()) && !hasRoutableIpv4(lp);
    }

    /** Only called for glasses networks, whose addresses are link-local and safe to log. */
    private static String describe(LinkProperties lp) {
        return lp == null ? "(no link properties)" : "iface=" + lp.getInterfaceName() + " addrs=" + lp.getLinkAddresses();
    }

    /** Prefers an address match in 169.254.2.0/24 over a bare eth0 name match. */
    @SuppressWarnings("deprecation") // getAllNetworks: the callback covers later changes.
    private static Network findGlassesNetwork() {
        ConnectivityManager cm;
        synchronized (LOCK) {
            cm = sConnectivity;
        }
        if (cm == null) {
            return null;
        }
        Network byName = null;
        try {
            for (Network n : cm.getAllNetworks()) {
                LinkProperties lp = linkProperties(n);
                if (hasGlassesAddress(lp)) {
                    return n;
                }
                if (byName == null && isGlassesNetwork(lp)) {
                    byName = n;
                }
            }
        } catch (RuntimeException e) {
            Log.e(TAG, "findGlassesNetwork failed", e);
        }
        return byName;
    }

    private static void rescan(String reason) {
        Network n = findGlassesNetwork();
        if (n == null) {
            Log.i(TAG, "rescan(" + reason + "): no glasses network; process stays on the default network");
            return;
        }
        Log.i(TAG, "rescan(" + reason + "): glasses network " + n + " " + describe(linkProperties(n)));
        bindIfNew(n, reason);
    }

    private static boolean isBound(Network network) {
        synchronized (LOCK) {
            return sBound != null && sBound.equals(network);
        }
    }

    private static void bindIfNew(Network network, String reason) {
        synchronized (LOCK) {
            if (sConnectivity == null || network.equals(sBound)) {
                return;
            }
            try {
                boolean ok = sConnectivity.bindProcessToNetwork(network);
                Log.i(TAG, "bindProcessToNetwork(" + network + ") [" + reason + "] -> " + ok);
                if (ok) {
                    sBound = network;
                }
            } catch (RuntimeException e) {
                Log.e(TAG, "bindProcessToNetwork(" + network + ") [" + reason + "] threw", e);
            }
        }
    }

    private static void unbind(String reason) {
        synchronized (LOCK) {
            if (sConnectivity == null) {
                return;
            }
            try {
                boolean ok = sConnectivity.bindProcessToNetwork(null);
                Log.i(TAG, "unbind [" + reason + "] (was " + sBound + ") -> " + ok);
            } catch (RuntimeException e) {
                Log.e(TAG, "unbind [" + reason + "] threw", e);
            }
            sBound = null;
        }
    }

    // ---- ContentProvider contract: this provider serves no data. ----

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        return null;
    }

    @Override
    public String getType(Uri uri) {
        return null;
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}
