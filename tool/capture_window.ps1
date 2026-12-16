param(
    [Parameter(Mandatory = $true)][string]$ExePath,
    [Parameter(Mandatory = $true)][string]$OutPath,
    [string]$WindowTitle = "KnowHub",
    [int]$ClickX = -1,
    [int]$ClickY = -1,
    [string]$AppArgs = "",
    [int]$WaitSeconds = 12
)

Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class Win32Capture {
    delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT point);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    public static IntPtr FindByProcess(uint pid, string title) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint owner;
            GetWindowThreadProcessId(h, out owner);
            if (owner != pid) return true;
            var sb = new StringBuilder(256);
            GetWindowText(h, sb, 256);
            if (sb.ToString().Contains(title)) {
                found = h;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    // Clicks at (x, y) measured from the top-left of the window rect
    // (i.e. the same coordinates shown in a window capture).
    public static void ClickAt(IntPtr hwnd, int x, int y) {
        RECT wr, cr;
        GetWindowRect(hwnd, out wr);
        GetClientRect(hwnd, out cr);
        POINT origin = new POINT();
        origin.X = 0; origin.Y = 0;
        ClientToScreen(hwnd, ref origin);
        int clientX = (wr.Left + x) - origin.X;
        int clientY = (wr.Top + y) - origin.Y;
        IntPtr lParam = (IntPtr)((clientY << 16) | (clientX & 0xFFFF));
        PostMessage(hwnd, 0x0200, IntPtr.Zero, lParam);      // WM_MOUSEMOVE
        PostMessage(hwnd, 0x0201, (IntPtr)1, lParam);        // WM_LBUTTONDOWN
        System.Threading.Thread.Sleep(60);
        PostMessage(hwnd, 0x0202, IntPtr.Zero, lParam);      // WM_LBUTTONUP
    }

    [StructLayout(LayoutKind.Sequential)] public struct RECT {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }
    [StructLayout(LayoutKind.Sequential)] public struct POINT {
        public int X;
        public int Y;
    }
}
"@

$process = if ($AppArgs -ne "") {
    Start-Process -FilePath $ExePath -ArgumentList $AppArgs -PassThru
} else {
    Start-Process -FilePath $ExePath -PassThru
}

$handle = [IntPtr]::Zero
for ($i = 0; $i -lt ($WaitSeconds * 4); $i++) {
    Start-Sleep -Milliseconds 250
    $handle = [Win32Capture]::FindByProcess([uint32]$process.Id, $WindowTitle)
    if ($handle -ne [IntPtr]::Zero) { break }
}

if ($handle -eq [IntPtr]::Zero) {
    Write-Output "no window for $ExePath"
    Stop-Process -Id $process.Id -Force
    exit 1
}

Start-Sleep -Milliseconds 2500

$rect = New-Object Win32Capture+RECT
[Win32Capture]::GetWindowRect($handle, [ref]$rect) | Out-Null
$width = $rect.Right - $rect.Left
$height = $rect.Bottom - $rect.Top

if ($ClickX -ge 0 -and $ClickY -ge 0) {
    [Win32Capture]::ClickAt($handle, $ClickX, $ClickY)
    Start-Sleep -Milliseconds 1800
}

$bitmap = New-Object System.Drawing.Bitmap $width, $height
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$hdc = $graphics.GetHdc()
$ok = [Win32Capture]::PrintWindow($handle, $hdc, 2)   # PW_RENDERFULLCONTENT
$graphics.ReleaseHdc($hdc)
$graphics.Dispose()
if (-not $ok) { Write-Output "PrintWindow failed" }
$bitmap.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
$bitmap.Dispose()

Stop-Process -Id $process.Id -Force
Write-Output "captured ${width}x${height}"
