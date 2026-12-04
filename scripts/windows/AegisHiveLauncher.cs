using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace AegisHiveLauncher
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;

            // 1. Check local release binary in builds\windows or root
            string[] candidateBinaries = new string[]
            {
                Path.Combine(baseDir, "builds", "windows", "aegis-hive.exe"),
                Path.Combine(baseDir, "aegis-hive.exe")
            };

            foreach (string bin in candidateBinaries)
            {
                if (File.Exists(bin))
                {
                    try
                    {
                        ProcessStartInfo psi = new ProcessStartInfo();
                        psi.FileName = bin;
                        psi.WorkingDirectory = Path.GetDirectoryName(bin);
                        psi.Arguments = string.Join(" ", args);
                        Process.Start(psi);
                        return;
                    }
                    catch (Exception ex)
                    {
                        MessageBox.Show(
                            "Не удалось запустить игру:\n" + ex.Message,
                            "Project: Aegis-Hive",
                            MessageBoxButtons.OK,
                            MessageBoxIcon.Error
                        );
                        return;
                    }
                }
            }

            // 2. If binary not found, launch AegisHive-Setup.exe to assist the user
            string setupExe = Path.Combine(baseDir, "AegisHive-Setup.exe");
            if (!File.Exists(setupExe))
            {
                setupExe = Path.Combine(baseDir, "builds", "windows", "AegisHive-Setup.exe");
            }

            if (File.Exists(setupExe))
            {
                try
                {
                    ProcessStartInfo psi = new ProcessStartInfo();
                    psi.FileName = setupExe;
                    psi.WorkingDirectory = Path.GetDirectoryName(setupExe);
                    Process.Start(psi);
                    return;
                }
                catch { }
            }

            // 3. Fallback message
            MessageBox.Show(
                "Скомпилированный бинарник игры не найден.\n\n" +
                "Пожалуйста, запустите AegisHive-Setup.exe для настройки и запуска, " +
                "или откройте проект в Godot Engine 4.7.2.",
                "Project: Aegis-Hive",
                MessageBoxButtons.OK,
                MessageBoxIcon.Information
            );
        }
    }
}
