# Patch Sascha Willems' Vulkan samples so Android can run --benchmark:
# args come from the system property debug.vks.args (adb shell setprop),
# relative result files go to the app's internal data dir, and the benchmark
# waits for the window/Vulkan init before rendering. No effect on Linux.
import sys, pathlib
root = pathlib.Path(sys.argv[1])
def sub(path, old, new):
    p = root / path; s = p.read_text()
    assert s.count(old) >= 1, (path, old[:40]); p.write_text(s.replace(old, new, 1))

sub("base/VulkanAndroid.h", "\t\tvoid getDeviceConfig();",
    "\t\tvoid getDeviceConfig();\n\t\tvoid loadArgsFromProperty(std::vector<const char*>& args);")
sub("base/VulkanAndroid.cpp", "\t\tvoid getDeviceConfig()",
"""\t\tvoid loadArgsFromProperty(std::vector<const char*>& args)
\t\t{
\t\t\tstatic std::vector<std::string> store;
\t\t\tchar value[PROP_VALUE_MAX] = {};
\t\t\t__system_property_get("debug.vks.args", value);
\t\t\tstd::istringstream ss(value);
\t\t\tstd::string tok;
\t\t\tstore.clear();
\t\t\tstore.push_back("vks");
\t\t\twhile (ss >> tok) store.push_back(tok);
\t\t\targs.clear();
\t\t\tfor (auto& t : store) args.push_back(t.c_str());
\t\t\tLOGD("debug.vks.args = '%s'", value);
\t\t}

\t\tvoid getDeviceConfig()""")
sub("base/VulkanAndroid.cpp", "\tnamespace android", "\tnamespace android_includes_dummy {}\n\tnamespace android")
p = root / "base/VulkanAndroid.cpp"; s = p.read_text()
s = s.replace('#include "VulkanAndroid.h"', '#include "VulkanAndroid.h"\n#if defined(__ANDROID__)\n#include <sstream>\n#include <string>\n#include <vector>\n#include <sys/system_properties.h>\n#endif', 1)
s = s.replace("\tnamespace android_includes_dummy {}\n", "")
p.write_text(s)
sub("base/Entrypoints.h",
    "\tvks::android::getDeviceConfig();																\\\n",
    "\tvks::android::getDeviceConfig();																\\\n\tvks::android::loadArgsFromProperty(VulkanExampleBase::args);									\\\n")
sub("base/vulkanexamplebase.cpp",
    "\t\tbenchmark.run([=, this] { render(); }, vulkanDevice->properties);",
"""#if defined(VK_USE_PLATFORM_ANDROID_KHR)
\t\twhile (!prepared && !androidApp->destroyRequested) {
\t\t\tint events; struct android_poll_source* source;
\t\t\tif (ALooper_pollOnce(-1, nullptr, &events, (void**)&source) >= 0 && source)
\t\t\t\tsource->process(androidApp, source);
\t\t}
\t\tif (!prepared) return;
\t\tLOGD("benchmark start %ux%u", width, height);
\t\tbenchmark.run([=, this] {
\t\t\trender();
\t\t\t// keep the activity responsive (no ANR dialog over the benchmark)
\t\t\tint ev; struct android_poll_source* src;
\t\t\twhile (ALooper_pollOnce(0, nullptr, &ev, (void**)&src) >= 0 && src)
\t\t\t\tsrc->process(androidApp, src);
\t\t}, vulkanDevice->properties);
#else
\t\tbenchmark.run([=, this] { render(); }, vulkanDevice->properties);
#endif""")
sub("base/vulkanexamplebase.cpp",
    "\t\t\tbenchmark.saveResults();\n\t\t}\n\t\treturn;",
"""\t\t\tbenchmark.saveResults();
\t\t}
#if defined(VK_USE_PLATFORM_ANDROID_KHR)
\t\tLOGD("benchmark done");
\t\tANativeActivity_finish(androidApp->activity);
#endif
\t\treturn;""")
sub("base/vulkanexamplebase.cpp",
    "\t\tbenchmark.filename = commandLineParser.getValueAsString(\"benchmarkresultfile\", benchmark.filename);",
"""\t\tbenchmark.filename = commandLineParser.getValueAsString("benchmarkresultfile", benchmark.filename);
#if defined(VK_USE_PLATFORM_ANDROID_KHR)
\t\tif (!benchmark.filename.empty() && benchmark.filename[0] != '/')
\t\t\tbenchmark.filename = std::string(androidApp->activity->internalDataPath) + "/" + benchmark.filename;
#endif""")
print("patched")
h = root / "base/VulkanAndroid.h"; t = h.read_text()
if "#include <vector>" not in t:
    t = t.replace("#pragma once", "#pragma once\n#include <vector>", 1); h.write_text(t)
print("vector include ok")
