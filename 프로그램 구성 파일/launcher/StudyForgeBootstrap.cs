using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

// No loading window: start the local server, then open the browser. Only a failure shows a dialog.
internal static class Program
{
    [STAThread]
    private static void Main()
    {
        string appDir = ResolveAppDir();
        string instanceId = InstanceId(appDir);
        bool first;
        using (Mutex mutex = new Mutex(true, "ExamStudyLaunch-" + instanceId, out first))
        {
            if (!first)
            {
                return; // another launch is already opening the browser
            }
            Launch(appDir, instanceId);
        }
    }

    private static void Launch(string appDir, string instanceId)
    {
        int? port = FindHealthyPort(instanceId);
        if (port != null)
        {
            OpenUrl(port.Value);
            return;
        }

        string coreExe = Path.Combine(appDir, "launcher", "ExamStudyCore.exe");
        DateTime fileDeadline = DateTime.UtcNow.AddSeconds(20);
        while (!File.Exists(coreExe) && DateTime.UtcNow < fileDeadline)
        {
            Thread.Sleep(350); // the folder may still be syncing
        }
        if (!File.Exists(coreExe))
        {
            ShowError("\uc2e4\ud589 \ud30c\uc77c\uc744 \ucc3e\uc744 \uc218 \uc5c6\uc2b5\ub2c8\ub2e4.", coreExe);
            return;
        }

        Process core;
        try
        {
            ProcessStartInfo startInfo = new ProcessStartInfo(coreExe);
            startInfo.WorkingDirectory = AppDomain.CurrentDomain.BaseDirectory;
            startInfo.UseShellExecute = false;
            startInfo.CreateNoWindow = true;
            startInfo.WindowStyle = ProcessWindowStyle.Hidden;
            startInfo.EnvironmentVariables["STUDYFORGE_NO_BROWSER"] = "1";
            core = Process.Start(startInfo);
        }
        catch (Exception ex)
        {
            ShowError("\uc2e4\ud589\ud558\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4.", ex.Message);
            return;
        }

        DateTime deadline = DateTime.UtcNow.AddSeconds(60);
        while (DateTime.UtcNow < deadline)
        {
            port = FindHealthyPort(instanceId);
            if (port != null)
            {
                OpenUrl(port.Value);
                return;
            }
            if (core.HasExited)
            {
                break;
            }
            Thread.Sleep(60);
        }
        ShowError("\uc2e4\ud589\ud558\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4.", Path.Combine(appDir, "launcher-error.log"));
    }

    private static string ResolveAppDir()
    {
        string folderName = "\ud504\ub85c\uadf8\ub7a8 \uad6c\uc131 \ud30c\uc77c";
        string baseDir = AppDomain.CurrentDomain.BaseDirectory;
        string currentDir = Directory.GetCurrentDirectory();
        string[] candidates = new string[]
        {
            Path.Combine(baseDir, folderName),
            Path.Combine(currentDir, folderName)
        };

        foreach (string candidate in candidates)
        {
            try
            {
                if (Directory.Exists(candidate))
                {
                    return Path.GetFullPath(candidate);
                }
            }
            catch
            {
            }
        }

        return Path.Combine(baseDir, folderName);
    }

    private static void OpenUrl(int port)
    {
        if (Environment.GetEnvironmentVariable("STUDYFORGE_NO_BROWSER") == "1")
        {
            return;
        }
        try
        {
            string url = "http://127.0.0.1:" + port + "/?sf_launch=" + DateTime.UtcNow.Ticks.ToString();
            Process.Start(new ProcessStartInfo(url)
            {
                UseShellExecute = true
            });
        }
        catch
        {
        }
    }

    private static string InstanceId(string appDir)
    {
        using (SHA1 sha1 = SHA1.Create())
        {
            byte[] hash = sha1.ComputeHash(Encoding.UTF8.GetBytes(appDir));
            StringBuilder builder = new StringBuilder();
            for (int index = 0; index < hash.Length; index++)
            {
                builder.Append(hash[index].ToString("x2"));
            }
            return builder.ToString().Substring(0, 16);
        }
    }

    private static int? FindHealthyPort(string instanceId)
    {
        foreach (int port in ListeningPorts())
        {
            try
            {
                HttpWebRequest request = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + port + "/api/health");
                request.Proxy = null;
                request.Timeout = 1200;
                request.ReadWriteTimeout = 1200;
                using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
                using (Stream stream = response.GetResponseStream())
                using (StreamReader reader = new StreamReader(stream, Encoding.UTF8))
                {
                    string body = reader.ReadToEnd();
                    if (body.IndexOf("\"instance_id\":\"" + instanceId + "\"", StringComparison.Ordinal) >= 0)
                    {
                        return port;
                    }
                }
            }
            catch
            {
            }
        }
        return null;
    }

    // Connecting to a closed port on Windows stalls, so read the list of listening ports instead.
    private static IEnumerable<int> ListeningPorts()
    {
        SortedSet<int> ports = new SortedSet<int>();
        foreach (IPEndPoint endpoint in IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners())
        {
            if (endpoint.Port >= 8765 && endpoint.Port <= 8785)
            {
                ports.Add(endpoint.Port);
            }
        }
        return ports;
    }

    private static void ShowError(string title, string detail)
    {
        MessageBox.Show(detail, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
