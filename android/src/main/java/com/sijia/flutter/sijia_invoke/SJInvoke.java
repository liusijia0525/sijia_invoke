package com.sijia.flutter.sijia_invoke;

import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;

/** 插件实例的弱引用注册表；所有访问均在主线程执行。 */
final class SJInvoke {
    private static final SJInvoke INSTANCE = new SJInvoke();

    private final List<WeakReference<SJInvokePlugin>> pluginReferences = new ArrayList<>();

    private SJInvoke() {
    }

    static SJInvoke shared() {
        return INSTANCE;
    }

    void addFlutterPlugin(SJInvokePlugin plugin) {
        if (plugin == null) {
            return;
        }
        boolean registered = false;
        Iterator<WeakReference<SJInvokePlugin>> references = pluginReferences.iterator();
        while (references.hasNext()) {
            SJInvokePlugin current = references.next().get();
            if (current == null) {
                references.remove();
            } else if (current == plugin) {
                registered = true;
            }
        }
        if (!registered) {
            pluginReferences.add(new WeakReference<>(plugin));
        }
    }

    void removeFlutterPlugin(SJInvokePlugin plugin) {
        Iterator<WeakReference<SJInvokePlugin>> references = pluginReferences.iterator();
        while (references.hasNext()) {
            SJInvokePlugin current = references.next().get();
            if (current == null || current == plugin) {
                references.remove();
            }
        }
    }

    List<SJInvokePlugin> getPluginList() {
        List<SJInvokePlugin> plugins = new ArrayList<>();
        Iterator<WeakReference<SJInvokePlugin>> references = pluginReferences.iterator();
        while (references.hasNext()) {
            SJInvokePlugin plugin = references.next().get();
            if (plugin == null) {
                references.remove();
            } else {
                plugins.add(plugin);
            }
        }
        return plugins;
    }
}
