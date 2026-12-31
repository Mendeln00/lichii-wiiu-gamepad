// Native helpers to set up the audio device (Tongerät), issue #47. C# 5, so Add-Type in Windows PowerShell 5.1
// compiles it too.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace LichiiGamepad.AudioSetup
{
    // Creates a root-enumerated device node and installs its driver, the way "devcon install" does
    // (research/audio-isolation.md, section 4 e). Needs admin rights.
    public static class RootDevice
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct SP_DEVINFO_DATA
        {
            public int cbSize;
            public Guid ClassGuid;
            public int DevInst;
            public IntPtr Reserved;
        }

        private const int DICD_GENERATE_ID = 0x1;
        private const int SPDRP_HARDWAREID = 0x1;
        private const int DIF_REMOVE = 0x5;
        private const int DIF_REGISTERDEVICE = 0x19;
        private const int INSTALLFLAG_FORCE = 0x1;
        private const int MAX_CLASS_NAME_LEN = 32;
        private const int MAX_DEVICE_ID_LEN = 200;

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool SetupDiGetINFClassW(string infName, out Guid classGuid, StringBuilder className, int classNameSize, out int requiredSize);

        [DllImport("setupapi.dll", SetLastError = true)]
        private static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid classGuid, IntPtr hwndParent);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool SetupDiCreateDeviceInfoW(IntPtr deviceInfoSet, string deviceName, ref Guid classGuid, string deviceDescription, IntPtr hwndParent, int creationFlags, ref SP_DEVINFO_DATA deviceInfoData);

        [DllImport("setupapi.dll", SetLastError = true)]
        private static extern bool SetupDiSetDeviceRegistryPropertyW(IntPtr deviceInfoSet, ref SP_DEVINFO_DATA deviceInfoData, int property, byte[] propertyBuffer, int propertyBufferSize);

        [DllImport("setupapi.dll", SetLastError = true)]
        private static extern bool SetupDiCallClassInstaller(int installFunction, IntPtr deviceInfoSet, ref SP_DEVINFO_DATA deviceInfoData);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool SetupDiGetDeviceInstanceIdW(IntPtr deviceInfoSet, ref SP_DEVINFO_DATA deviceInfoData, StringBuilder deviceInstanceId, int deviceInstanceIdSize, out int requiredSize);

        [DllImport("setupapi.dll", SetLastError = true)]
        private static extern bool SetupDiDestroyDeviceInfoList(IntPtr deviceInfoSet);

        [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr hwndParent, string hardwareId, string fullInfPath, int installFlags, [MarshalAs(UnmanagedType.Bool)] out bool rebootRequired);

        private static Win32Exception LastError(string step)
        {
            int code = Marshal.GetLastWin32Error();
            return new Win32Exception(code, step + ": " + new Win32Exception(code).Message + " (0x" + code.ToString("X8") + ")");
        }

        // Returns the instance ID of the new device node, e.g. ROOT\MEDIA\0001. Removes the node again when its
        // driver does not install, so no device without driver stays behind.
        public static string Install(string infPath, string hardwareId, out bool rebootRequired)
        {
            rebootRequired = false;
            Guid classGuid;
            int required;
            StringBuilder className = new StringBuilder(MAX_CLASS_NAME_LEN);
            if (!SetupDiGetINFClassW(infPath, out classGuid, className, className.Capacity, out required))
            {
                throw LastError("SetupDiGetINFClass");
            }

            IntPtr set = SetupDiCreateDeviceInfoList(ref classGuid, IntPtr.Zero);
            if (set == new IntPtr(-1))
            {
                throw LastError("SetupDiCreateDeviceInfoList");
            }
            try
            {
                SP_DEVINFO_DATA data = new SP_DEVINFO_DATA();
                data.cbSize = Marshal.SizeOf(typeof(SP_DEVINFO_DATA));
                if (!SetupDiCreateDeviceInfoW(set, className.ToString(), ref classGuid, null, IntPtr.Zero, DICD_GENERATE_ID, ref data))
                {
                    throw LastError("SetupDiCreateDeviceInfo");
                }
                // REG_MULTI_SZ: the ID, then an empty string.
                byte[] ids = Encoding.Unicode.GetBytes(hardwareId + "\0\0");
                if (!SetupDiSetDeviceRegistryPropertyW(set, ref data, SPDRP_HARDWAREID, ids, ids.Length))
                {
                    throw LastError("SetupDiSetDeviceRegistryProperty");
                }
                if (!SetupDiCallClassInstaller(DIF_REGISTERDEVICE, set, ref data))
                {
                    throw LastError("DIF_REGISTERDEVICE");
                }

                try
                {
                    StringBuilder instanceId = new StringBuilder(MAX_DEVICE_ID_LEN);
                    if (!SetupDiGetDeviceInstanceIdW(set, ref data, instanceId, instanceId.Capacity, out required))
                    {
                        throw LastError("SetupDiGetDeviceInstanceId");
                    }
                    // Only this new node has the hardware ID: the caller checked that no other device has it.
                    if (!UpdateDriverForPlugAndPlayDevicesW(IntPtr.Zero, hardwareId, infPath, INSTALLFLAG_FORCE, out rebootRequired))
                    {
                        throw LastError("UpdateDriverForPlugAndPlayDevices");
                    }
                    return instanceId.ToString();
                }
                catch
                {
                    SetupDiCallClassInstaller(DIF_REMOVE, set, ref data);
                    throw;
                }
            }
            finally
            {
                SetupDiDestroyDeviceInfoList(set);
            }
        }
    }

    // Reads and sets the default playback device per role (0 Console, 1 Multimedia, 2 Communications).
    public static class DefaultEndpoint
    {
        // Only the vtable slots up to the last method used are declared.
        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
            [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
        }

        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            [PreserveSig] int Activate(ref Guid iid, int context, IntPtr parameters, out IntPtr instance);
            [PreserveSig] int OpenPropertyStore(int access, out IntPtr store);
            [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        }

        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class MMDeviceEnumerator { }

        // Undocumented, Windows 7 and later. Apollo and Sunshine set the default device with it
        // (research/audio-isolation.md, section 1). Only the slot order matters here.
        [ComImport, Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IPolicyConfig
        {
            [PreserveSig] int GetMixFormat(IntPtr deviceId, IntPtr format);
            [PreserveSig] int GetDeviceFormat(IntPtr deviceId, int isDefault, IntPtr format);
            [PreserveSig] int ResetDeviceFormat(IntPtr deviceId);
            [PreserveSig] int SetDeviceFormat(IntPtr deviceId, IntPtr endpointFormat, IntPtr mixFormat);
            [PreserveSig] int GetProcessingPeriod(IntPtr deviceId, int isDefault, IntPtr defaultPeriod, IntPtr minimumPeriod);
            [PreserveSig] int SetProcessingPeriod(IntPtr deviceId, IntPtr period);
            [PreserveSig] int GetShareMode(IntPtr deviceId, IntPtr mode);
            [PreserveSig] int SetShareMode(IntPtr deviceId, IntPtr mode);
            [PreserveSig] int GetPropertyValue(IntPtr deviceId, IntPtr key, IntPtr value);
            [PreserveSig] int SetPropertyValue(IntPtr deviceId, IntPtr key, IntPtr value);
            [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string deviceId, int role);
            [PreserveSig] int SetEndpointVisibility(IntPtr deviceId, int visible);
        }

        [ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
        private class PolicyConfigClient { }

        private const int eRender = 0;
        private const int E_NOTFOUND = unchecked((int)0x80070490);

        // Returns the endpoint ID of the default playback device for the role, or null when there is none.
        public static string Get(int role)
        {
            IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
            try
            {
                IMMDevice device;
                int result = enumerator.GetDefaultAudioEndpoint(eRender, role, out device);
                if (result == E_NOTFOUND)
                {
                    return null;
                }
                Marshal.ThrowExceptionForHR(result);
                try
                {
                    string id;
                    Marshal.ThrowExceptionForHR(device.GetId(out id));
                    return id;
                }
                finally
                {
                    Marshal.ReleaseComObject(device);
                }
            }
            finally
            {
                Marshal.ReleaseComObject(enumerator);
            }
        }

        public static void Set(string endpointId, int role)
        {
            IPolicyConfig policy = (IPolicyConfig)new PolicyConfigClient();
            try
            {
                Marshal.ThrowExceptionForHR(policy.SetDefaultEndpoint(endpointId, role));
            }
            finally
            {
                Marshal.ReleaseComObject(policy);
            }
        }
    }

    // One playback device as Core Audio reports it.
    public sealed class PlaybackEndpointInfo
    {
        // Endpoint ID, e.g. {0.0.0.00000000}.{...}. Its device node is SWD\MMDEVAPI\<Id>.
        public string Id;
        // PKEY_Device_FriendlyName, the name the sound settings show and Lichii and toffee-cli compare.
        // Null when the device has none.
        public string Name;
        // DEVICE_STATE_*: 1 active, 2 disabled, 4 not present, 8 unplugged.
        public int State;
    }

    // Lists the playback devices (render endpoints) in the order Core Audio reports them, as Lichii and
    // toffee-cli read them.
    public static class PlaybackEndpoint
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct PropertyKey { public Guid FormatId; public int PropertyId; }

        // Large enough for PROPVARIANT on x86 (16 bytes) and x64 (24 bytes).
        [StructLayout(LayoutKind.Explicit, Size = 24)]
        private struct PropVariant { [FieldOffset(0)] public ushort VarType; [FieldOffset(8)] public IntPtr Pointer; }

        // Only the vtable slots up to the last method used are declared.
        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
        }

        [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceCollection
        {
            [PreserveSig] int GetCount(out int count);
            [PreserveSig] int Item(int index, out IMMDevice device);
        }

        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            [PreserveSig] int Activate(ref Guid iid, int context, IntPtr parameters, out IntPtr instance);
            [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore store);
            [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
            [PreserveSig] int GetState(out int state);
        }

        [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IPropertyStore
        {
            [PreserveSig] int GetCount(out int count);
            [PreserveSig] int GetAt(int index, out PropertyKey key);
            [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant value);
        }

        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class MMDeviceEnumerator { }

        [DllImport("ole32.dll")]
        private static extern int PropVariantClear(ref PropVariant value);

        private const int eRender = 0;
        private const int STGM_READ = 0;
        private const ushort VT_LPWSTR = 31;

        // stateMask combines DEVICE_STATE_*; 15 lists all of them.
        public static PlaybackEndpointInfo[] List(int stateMask)
        {
            PropertyKey friendlyName = new PropertyKey();
            friendlyName.FormatId = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0");
            friendlyName.PropertyId = 14;

            List<PlaybackEndpointInfo> result = new List<PlaybackEndpointInfo>();
            IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
            try
            {
                IMMDeviceCollection devices;
                Marshal.ThrowExceptionForHR(enumerator.EnumAudioEndpoints(eRender, stateMask, out devices));
                try
                {
                    int count;
                    Marshal.ThrowExceptionForHR(devices.GetCount(out count));
                    for (int i = 0; i < count; i++)
                    {
                        IMMDevice device;
                        Marshal.ThrowExceptionForHR(devices.Item(i, out device));
                        try
                        {
                            PlaybackEndpointInfo item = new PlaybackEndpointInfo();
                            Marshal.ThrowExceptionForHR(device.GetId(out item.Id));
                            Marshal.ThrowExceptionForHR(device.GetState(out item.State));
                            item.Name = ReadName(device, ref friendlyName);
                            result.Add(item);
                        }
                        finally
                        {
                            Marshal.ReleaseComObject(device);
                        }
                    }
                }
                finally
                {
                    Marshal.ReleaseComObject(devices);
                }
            }
            finally
            {
                Marshal.ReleaseComObject(enumerator);
            }
            return result.ToArray();
        }

        // A device that is no longer present may have no name; then null.
        private static string ReadName(IMMDevice device, ref PropertyKey key)
        {
            IPropertyStore store;
            if (device.OpenPropertyStore(STGM_READ, out store) < 0)
            {
                return null;
            }
            try
            {
                PropVariant value;
                if (store.GetValue(ref key, out value) < 0)
                {
                    return null;
                }
                try
                {
                    return value.VarType == VT_LPWSTR ? Marshal.PtrToStringUni(value.Pointer) : null;
                }
                finally
                {
                    PropVariantClear(ref value);
                }
            }
            finally
            {
                Marshal.ReleaseComObject(store);
            }
        }
    }
}
