function Invoke-VulkanNativeProbe {
    [CmdletBinding()]
    param()

    $probeResult = [PSCustomObject]@{
        VulkanPresent = $false
        InstanceApi   = $null
        Devices       = @()
        Source        = 'none'
        Error         = $null
    }

    $vulkanDll = Join-Path -Path ([System.Environment]::SystemDirectory) -ChildPath 'vulkan-1.dll'
    if (-not (Test-Path -LiteralPath $vulkanDll -PathType Leaf)) {
        return $probeResult
    }

    if (-not ('DXVKManager.Native.VulkanProbe' -as [type])) {
        $cs = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace DXVKManager.Native {
    public static class VulkanProbe {
        [StructLayout(LayoutKind.Sequential)]
        private struct VkApplicationInfo {
            public uint sType;
            public IntPtr pNext;
            public IntPtr pApplicationName;
            public uint applicationVersion;
            public IntPtr pEngineName;
            public uint engineVersion;
            public uint apiVersion;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct VkInstanceCreateInfo {
            public uint sType;
            public IntPtr pNext;
            public uint flags;
            public IntPtr pApplicationInfo;
            public uint enabledLayerCount;
            public IntPtr ppEnabledLayerNames;
            public uint enabledExtensionCount;
            public IntPtr ppEnabledExtensionNames;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct VkPhysicalDeviceProperties {
            public uint apiVersion;
            public uint driverVersion;
            public uint vendorID;
            public uint deviceID;
            public uint deviceType;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)]
            public byte[] deviceName;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)]
            public byte[] pipelineCacheUUID;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 512)]
            public byte[] limitsAndSparsePadding;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct VkExtensionProperties {
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)]
            public byte[] extensionName;
            public uint specVersion;
        }

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern int vkEnumerateInstanceVersion(out uint pApiVersion);

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern int vkCreateInstance(ref VkInstanceCreateInfo pCreateInfo, IntPtr pAllocator, out IntPtr pInstance);

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern void vkDestroyInstance(IntPtr instance, IntPtr pAllocator);

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern int vkEnumeratePhysicalDevices(IntPtr instance, ref uint pPhysicalDeviceCount, [Out] IntPtr[] pPhysicalDevices);

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern void vkGetPhysicalDeviceProperties(IntPtr physicalDevice, out VkPhysicalDeviceProperties pProperties);

        [DllImport("vulkan-1.dll", CallingConvention = CallingConvention.Winapi)]
        private static extern int vkEnumerateDeviceExtensionProperties(IntPtr physicalDevice, IntPtr pLayerName, ref uint pPropertyCount, IntPtr pProperties);

        public sealed class DeviceSummary {
            public string DeviceName;
            public uint ApiVersionRaw;
            public uint VendorId;
            public uint DeviceId;
            public uint DriverVersion;
            public uint DeviceType;
            public string[] Extensions;
        }

        public static DeviceSummary[] ProbeDevices(out uint instanceApiVersion) {
            instanceApiVersion = 0;
            try {
                uint ver = 0;
                if (vkEnumerateInstanceVersion(out ver) == 0) {
                    instanceApiVersion = ver;
                }
            }
            catch {
                instanceApiVersion = (1u << 22); // Vulkan 1.0 fallback
            }

            IntPtr instance = IntPtr.Zero;
            IntPtr pAppInfo = IntPtr.Zero;
            IntPtr pAppName = IntPtr.Zero;
            try {
                pAppName = Marshal.StringToHGlobalAnsi("DXVKManager");
                VkApplicationInfo appInfo = new VkApplicationInfo();
                appInfo.sType = 0; // VK_STRUCTURE_TYPE_APPLICATION_INFO
                appInfo.pApplicationName = pAppName;
                appInfo.applicationVersion = 1;
                appInfo.pEngineName = pAppName;
                appInfo.engineVersion = 1;
                appInfo.apiVersion = (1u << 22) | (3u << 12);

                pAppInfo = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(VkApplicationInfo)));
                Marshal.StructureToPtr(appInfo, pAppInfo, false);

                VkInstanceCreateInfo ci = new VkInstanceCreateInfo();
                ci.sType = 1; // VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO
                ci.pApplicationInfo = pAppInfo;

                int res = vkCreateInstance(ref ci, IntPtr.Zero, out instance);
                if (res != 0 || instance == IntPtr.Zero) {
                    return new DeviceSummary[0];
                }

                uint devCount = 0;
                res = vkEnumeratePhysicalDevices(instance, ref devCount, null);
                if (res != 0 || devCount == 0) {
                    return new DeviceSummary[0];
                }

                IntPtr[] phys = new IntPtr[devCount];
                res = vkEnumeratePhysicalDevices(instance, ref devCount, phys);
                if (res != 0) {
                    return new DeviceSummary[0];
                }

                List<DeviceSummary> list = new List<DeviceSummary>();
                for (int i = 0; i < devCount; i++) {
                    VkPhysicalDeviceProperties props;
                    vkGetPhysicalDeviceProperties(phys[i], out props);

                    string name = Encoding.UTF8.GetString(props.deviceName).Split('\0')[0];
                    uint extCount = 0;
                    List<string> exts = new List<string>();
                    if (vkEnumerateDeviceExtensionProperties(phys[i], IntPtr.Zero, ref extCount, IntPtr.Zero) == 0 && extCount > 0) {
                        int structSize = Marshal.SizeOf(typeof(VkExtensionProperties));
                        IntPtr buf = Marshal.AllocHGlobal((int)extCount * structSize);
                        try {
                            if (vkEnumerateDeviceExtensionProperties(phys[i], IntPtr.Zero, ref extCount, buf) == 0) {
                                for (int e = 0; e < extCount; e++) {
                                    IntPtr itemPtr = new IntPtr(buf.ToInt64() + (e * structSize));
                                    VkExtensionProperties ep = (VkExtensionProperties)Marshal.PtrToStructure(itemPtr, typeof(VkExtensionProperties));
                                    string extName = Encoding.UTF8.GetString(ep.extensionName).Split('\0')[0];
                                    if (!string.IsNullOrEmpty(extName)) {
                                        exts.Add(extName);
                                    }
                                }
                            }
                        }
                        finally {
                            Marshal.FreeHGlobal(buf);
                        }
                    }

                    DeviceSummary ds = new DeviceSummary();
                    ds.DeviceName = name;
                    ds.ApiVersionRaw = props.apiVersion;
                    ds.VendorId = props.vendorID;
                    ds.DeviceId = props.deviceID;
                    ds.DriverVersion = props.driverVersion;
                    ds.DeviceType = props.deviceType;
                    ds.Extensions = exts.ToArray();
                    list.Add(ds);
                }
                return list.ToArray();
            }
            finally {
                if (instance != IntPtr.Zero) {
                    vkDestroyInstance(instance, IntPtr.Zero);
                }
                if (pAppInfo != IntPtr.Zero) {
                    Marshal.FreeHGlobal(pAppInfo);
                }
                if (pAppName != IntPtr.Zero) {
                    Marshal.FreeHGlobal(pAppName);
                }
            }
        }
    }
}
'@
        try {
            Add-Type -TypeDefinition $cs -ErrorAction Stop | Out-Null
        }
        catch {
            $probeResult.Error = $_.Exception.Message
            return $probeResult
        }
    }

    try {
        [uint32]$instApi = 0
        $devs = [DXVKManager.Native.VulkanProbe]::ProbeDevices([ref]$instApi)
        $formatVer = {
            param([uint32]$raw)
            if ($raw -eq 0) { return $null }
            $maj = ($raw -shr 22) -band 0x7F
            $min = ($raw -shr 12) -band 0x3FF
            $pat = $raw -band 0xFFF
            return ("{0}.{1}.{2}" -f $maj, $min, $pat)
        }

        $mapped = @()
        foreach ($d in $devs) {
            $mapped += [PSCustomObject]@{
                DeviceName    = $d.DeviceName
                ApiVersion    = (& $formatVer $d.ApiVersionRaw)
                VendorId      = ('{0:X4}' -f $d.VendorId)
                DeviceId      = ('{0:X4}' -f $d.DeviceId)
                DriverVersion = $d.DriverVersion
                DeviceType    = $d.DeviceType
                Extensions    = @($d.Extensions)
            }
        }

        $probeResult.VulkanPresent = ($mapped.Count -gt 0 -or $instApi -gt 0)
        $probeResult.InstanceApi = (& $formatVer $instApi)
        $probeResult.Devices = $mapped
        $probeResult.Source = 'vulkan-1.dll'
        return $probeResult
    }
    catch {
        $probeResult.Error = $_.Exception.Message
    }

    # Fallback para vulkaninfo
    $vkInfo = Get-Command -Name 'vulkaninfo' -ErrorAction SilentlyContinue
    if ($vkInfo) {
        try {
            $out = & $vkInfo.Source --summary 2>&1 | Out-String
            if ($out -match 'apiVersion\s*=\s*([0-9]+\.[0-9]+\.[0-9]+)') {
                $probeResult.VulkanPresent = $true
                $probeResult.InstanceApi = $Matches[1]
                $probeResult.Source = 'vulkaninfo'
            }
        }
        catch {
            $probeResult.Error = $_.Exception.Message
        }
    }

    return $probeResult
}
