using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AegisHiveSetup
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            // Enable TLS 1.2 for GitHub and Microsoft downloads
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new SetupForm());
        }
    }

    internal sealed class SetupForm : Form
    {
        private const string AppName = "Project: Aegis-Hive";
        private const string AppVersion = "0.5.0";
        private const string GodotVersion = "4.7.2";
        private const string GodotWin64Url = "https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip";
        private const string OfflineInstallerUrl = "https://github.com/Amirrima37/AEGIS-HIVE/releases/latest/download/AegisHive-Setup-x64.exe";

        // Brutalist Aegis-Hive palette
        private static readonly Color BgMain = Color.FromArgb(18, 22, 30);
        private static readonly Color BgPanel = Color.FromArgb(26, 32, 44);
        private static readonly Color BorderColor = Color.FromArgb(56, 66, 82);
        private static readonly Color AccentAmber = Color.FromArgb(245, 158, 11);
        private static readonly Color TextLight = Color.FromArgb(241, 245, 249);
        private static readonly Color TextMuted = Color.FromArgb(148, 163, 184);
        private static readonly Color OkGreen = Color.FromArgb(74, 222, 128);
        private static readonly Color WarnYellow = Color.FromArgb(250, 204, 21);

        private TextBox _txtInstallDir;
        private Button _btnBrowse;
        private Label _lblStatusOs;
        private Label _lblStatusVc;
        private Label _lblStatusVulkan;
        private Label _lblStatusGodot;
        private Label _lblSourceMode;

        private CheckBox _chkInstallVc;
        private CheckBox _chkInstallGodot;
        private CheckBox _chkDesktopShortcut;
        private CheckBox _chkStartMenu;
        private CheckBox _chkOpenGlMode;

        private ProgressBar _progressBar;
        private TextBox _txtLog;
        private Button _btnInstall;
        private Button _btnLaunch;
        private Button _btnClose;

        private bool _vcInstalled;
        private bool _vulkanAvailable;
        private string _detectedGodotPath;
        private string _localBinaryDir;
        private string _repoRootDir;
        private string _installedExePath;
        private bool _isInstalling;

        public SetupForm()
        {
            Text = AppName + " — Установщик (v" + AppVersion + ")";
            Size = new Size(640, 620);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = BgMain;
            ForeColor = TextLight;
            Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);

            try
            {
                Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch
            {
                // Ignore if no icon embedded
            }

            BuildUi();
            RunDiagnostics();
        }

        private void BuildUi()
        {
            // Header panel
            Panel header = new Panel();
            header.Dock = DockStyle.Top;
            header.Height = 68;
            header.BackColor = BgPanel;
            header.Padding = new Padding(18, 12, 18, 10);

            Label lblTitle = new Label();
            lblTitle.Text = "PROJECT: AEGIS-HIVE";
            lblTitle.Font = new Font("Segoe UI", 16f, FontStyle.Bold);
            lblTitle.ForeColor = AccentAmber;
            lblTitle.AutoSize = true;
            lblTitle.Location = new Point(18, 10);

            Label lblSub = new Label();
            lblSub.Text = "Установщик Windows x64 и автоматическая проверка зависимостей";
            lblSub.Font = new Font("Segoe UI", 9f, FontStyle.Regular);
            lblSub.ForeColor = TextMuted;
            lblSub.AutoSize = true;
            lblSub.Location = new Point(20, 40);

            Panel accentLine = new Panel();
            accentLine.Dock = DockStyle.Bottom;
            accentLine.Height = 2;
            accentLine.BackColor = AccentAmber;

            header.Controls.Add(lblTitle);
            header.Controls.Add(lblSub);
            header.Controls.Add(accentLine);
            Controls.Add(header);

            int y = 82;

            // Diagnostics box
            Panel diagPanel = new Panel();
            diagPanel.Location = new Point(18, y);
            diagPanel.Size = new Size(588, 128);
            diagPanel.BackColor = BgPanel;
            diagPanel.BorderStyle = BorderStyle.FixedSingle;

            Label lblDiagTitle = new Label();
            lblDiagTitle.Text = "ДИАГНОСТИКА СИСТЕМЫ";
            lblDiagTitle.Font = new Font("Segoe UI", 8.5f, FontStyle.Bold);
            lblDiagTitle.ForeColor = AccentAmber;
            lblDiagTitle.Location = new Point(10, 8);
            lblDiagTitle.AutoSize = true;
            diagPanel.Controls.Add(lblDiagTitle);

            _lblStatusOs = CreateDiagLabel(diagPanel, 10, 28);
            _lblStatusVc = CreateDiagLabel(diagPanel, 10, 47);
            _lblStatusVulkan = CreateDiagLabel(diagPanel, 10, 66);
            _lblStatusGodot = CreateDiagLabel(diagPanel, 10, 85);
            _lblSourceMode = CreateDiagLabel(diagPanel, 10, 104);

            Controls.Add(diagPanel);
            y += 138;

            // Install path
            Label lblDir = new Label();
            lblDir.Text = "Папка установки:";
            lblDir.ForeColor = TextLight;
            lblDir.Location = new Point(18, y);
            lblDir.AutoSize = true;
            Controls.Add(lblDir);
            y += 22;

            _txtInstallDir = new TextBox();
            _txtInstallDir.Location = new Point(18, y);
            _txtInstallDir.Size = new Size(488, 25);
            _txtInstallDir.BackColor = BgPanel;
            _txtInstallDir.ForeColor = TextLight;
            _txtInstallDir.BorderStyle = BorderStyle.FixedSingle;
            _txtInstallDir.Text = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs",
                "Project Aegis-Hive"
            );
            Controls.Add(_txtInstallDir);

            _btnBrowse = new Button();
            _btnBrowse.Text = "Обзор...";
            _btnBrowse.Location = new Point(514, y - 1);
            _btnBrowse.Size = new Size(92, 26);
            StyleSecondaryButton(_btnBrowse);
            _btnBrowse.Click += OnBrowseClick;
            Controls.Add(_btnBrowse);
            y += 34;

            // Checkboxes panel
            Panel optPanel = new Panel();
            optPanel.Location = new Point(18, y);
            optPanel.Size = new Size(588, 128);
            optPanel.BackColor = BgPanel;
            optPanel.BorderStyle = BorderStyle.FixedSingle;

            _chkInstallVc = CreateCheckBox(optPanel, "Доустановить Visual C++ Redistributable 2015-2022 (x64)", 12, 10);
            _chkDesktopShortcut = CreateCheckBox(optPanel, "Создать ярлык на Рабочем столе", 12, 33);
            _chkDesktopShortcut.Checked = true;
            _chkStartMenu = CreateCheckBox(optPanel, "Добавить в меню «Пуск» (+ ярлык режима совместимости OpenGL)", 12, 56);
            _chkStartMenu.Checked = true;
            _chkOpenGlMode = CreateCheckBox(optPanel, "Запускать в режиме совместимости OpenGL 3 (для старых видеокарт без Vulkan)", 12, 79);
            _chkInstallGodot = CreateCheckBox(optPanel, "Установить Godot Engine " + GodotVersion + " (опционально — для разработки / запуска исходников)", 12, 102);

            Controls.Add(optPanel);
            y += 138;

            // Progress bar
            _progressBar = new ProgressBar();
            _progressBar.Location = new Point(18, y);
            _progressBar.Size = new Size(588, 18);
            _progressBar.Minimum = 0;
            _progressBar.Maximum = 100;
            Controls.Add(_progressBar);
            y += 26;

            // Log output
            _txtLog = new TextBox();
            _txtLog.Location = new Point(18, y);
            _txtLog.Size = new Size(588, 92);
            _txtLog.Multiline = true;
            _txtLog.ReadOnly = true;
            _txtLog.ScrollBars = ScrollBars.Vertical;
            _txtLog.BackColor = Color.FromArgb(12, 15, 22);
            _txtLog.ForeColor = TextMuted;
            _txtLog.Font = new Font("Consolas", 8.5f);
            _txtLog.BorderStyle = BorderStyle.FixedSingle;
            Controls.Add(_txtLog);
            y += 102;

            // Action buttons
            _btnInstall = new Button();
            _btnInstall.Text = "УСТАНОВИТЬ";
            _btnInstall.Location = new Point(18, y);
            _btnInstall.Size = new Size(210, 36);
            _btnInstall.BackColor = AccentAmber;
            _btnInstall.ForeColor = Color.FromArgb(15, 18, 25);
            _btnInstall.FlatStyle = FlatStyle.Flat;
            _btnInstall.FlatAppearance.BorderSize = 0;
            _btnInstall.Font = new Font("Segoe UI", 10f, FontStyle.Bold);
            _btnInstall.Cursor = Cursors.Hand;
            _btnInstall.Click += OnInstallClick;
            Controls.Add(_btnInstall);

            _btnLaunch = new Button();
            _btnLaunch.Text = "ЗАПУСТИТЬ ИГРУ";
            _btnLaunch.Location = new Point(238, y);
            _btnLaunch.Size = new Size(210, 36);
            StyleSecondaryButton(_btnLaunch);
            _btnLaunch.Font = new Font("Segoe UI", 9.5f, FontStyle.Bold);
            _btnLaunch.Enabled = false;
            _btnLaunch.Click += OnLaunchClick;
            Controls.Add(_btnLaunch);

            _btnClose = new Button();
            _btnClose.Text = "Выход";
            _btnClose.Location = new Point(496, y);
            _btnClose.Size = new Size(110, 36);
            StyleSecondaryButton(_btnClose);
            _btnClose.Click += delegate { Close(); };
            Controls.Add(_btnClose);
        }

        private Label CreateDiagLabel(Control parent, int x, int y)
        {
            Label lbl = new Label();
            lbl.Location = new Point(x, y);
            lbl.Size = new Size(566, 18);
            lbl.ForeColor = TextLight;
            lbl.Font = new Font("Segoe UI", 8.8f);
            parent.Controls.Add(lbl);
            return lbl;
        }

        private CheckBox CreateCheckBox(Control parent, string text, int x, int y)
        {
            CheckBox chk = new CheckBox();
            chk.Text = text;
            chk.Location = new Point(x, y);
            chk.AutoSize = true;
            chk.ForeColor = TextLight;
            parent.Controls.Add(chk);
            return chk;
        }

        private void StyleSecondaryButton(Button btn)
        {
            btn.BackColor = Color.FromArgb(35, 42, 56);
            btn.ForeColor = TextLight;
            btn.FlatStyle = FlatStyle.Flat;
            btn.FlatAppearance.BorderColor = BorderColor;
            btn.FlatAppearance.BorderSize = 1;
            btn.Cursor = Cursors.Hand;
        }

        private void RunDiagnostics()
        {
            // 1. OS 64-bit check
            bool is64 = Environment.Is64BitOperatingSystem;
            _lblStatusOs.Text = is64
                ? "[OK] ОС: Windows 64-bit (" + Environment.OSVersion.VersionString + ")"
                : "[!] ОС: Требуется 64-битная Windows!";
            _lblStatusOs.ForeColor = is64 ? OkGreen : WarnYellow;

            // 2. VC++ Redistributable 2015-2022 x64
            _vcInstalled = CheckVcRedistInstalled();
            _lblStatusVc.Text = _vcInstalled
                ? "[OK] Visual C++ Redistributable (x64): Установлен"
                : "[!] Visual C++ Redistributable (x64): Не найден — будет доустановлен";
            _lblStatusVc.ForeColor = _vcInstalled ? OkGreen : WarnYellow;
            _chkInstallVc.Checked = !_vcInstalled;

            // 3. Vulkan check
            string sysDir = Environment.GetFolderPath(Environment.SpecialFolder.System);
            _vulkanAvailable = File.Exists(Path.Combine(sysDir, "vulkan-1.dll"));
            _lblStatusVulkan.Text = _vulkanAvailable
                ? "[OK] Графика Vulkan: Поддерживается (режим Forward+)"
                : "[!] Графика Vulkan: vulkan-1.dll не найден — включен режим OpenGL 3";
            _lblStatusVulkan.ForeColor = _vulkanAvailable ? OkGreen : WarnYellow;
            _chkOpenGlMode.Checked = !_vulkanAvailable;

            // 4. Godot check
            _detectedGodotPath = FindGodotExecutable();
            if (!string.IsNullOrEmpty(_detectedGodotPath))
            {
                _lblStatusGodot.Text = "[OK] Godot Engine: Найден (" + Path.GetFileName(_detectedGodotPath) + ")";
                _lblStatusGodot.ForeColor = OkGreen;
            }
            else
            {
                _lblStatusGodot.Text = "[i] Godot Engine: Не установлен (для готового .exe не требуется)";
                _lblStatusGodot.ForeColor = TextMuted;
            }

            // 5. Locate local binaries or source repo
            string exeDir = Path.GetDirectoryName(Application.ExecutablePath);
            _localBinaryDir = FindLocalBinaryDirectory(exeDir);
            _repoRootDir = FindRepoRoot(exeDir);

            if (!string.IsNullOrEmpty(_localBinaryDir))
            {
                _lblSourceMode.Text = "[OK] Локальная игра готова к запуску";
                _lblSourceMode.ForeColor = OkGreen;
                _installedExePath = Path.Combine(_localBinaryDir, "aegis-hive.exe");
                _btnLaunch.Text = "ЗАПУСТИТЬ СЕЙЧАС";
                _btnLaunch.Enabled = true;
                AppendLog("Найдена локальная сборка игры: " + _localBinaryDir);
                AppendLog("Доступен мгновенный запуск игры кнопкой «ЗАПУСТИТЬ СЕЙЧАС».");
            }
            else if (!string.IsNullOrEmpty(_repoRootDir))
            {
                _lblSourceMode.Text = "[i] Запуск из исходников доступен через Godot (" + GodotVersion + ")";
                _lblSourceMode.ForeColor = WarnYellow;
                if (!string.IsNullOrEmpty(_detectedGodotPath))
                {
                    _installedExePath = _detectedGodotPath;
                    _btnLaunch.Text = "ЗАПУСК ИЗ ИСХОДНИКОВ";
                    _btnLaunch.Enabled = true;
                    AppendLog("Обнаружен Godot Engine: доступен прямой запуск проекта из исходников.");
                }
                else
                {
                    _chkInstallGodot.Checked = true;
                }
                AppendLog("Обнаружен корень репозитория: " + _repoRootDir);
            }
            else
            {
                _lblSourceMode.Text = "[i] Режим установки: Онлайн-загрузка релиза с GitHub";
                _lblSourceMode.ForeColor = AccentAmber;
                AppendLog("Локальный бинарник не найден — при установке будет загружен релиз с GitHub.");
            }
        }

        private static bool CheckVcRedistInstalled()
        {
            string[] keys = new string[]
            {
                @"SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64",
                @"SOFTWARE\WOW6432Node\Microsoft\VisualStudio\14.0\VC\Runtimes\x64"
            };
            foreach (string k in keys)
            {
                try
                {
                    using (RegistryKey rk = Registry.LocalMachine.OpenSubKey(k))
                    {
                        if (rk != null)
                        {
                            object val = rk.GetValue("Installed");
                            if (val != null && Convert.ToInt32(val) == 1)
                                return true;
                        }
                    }
                }
                catch
                {
                    // Ignore registry permission issues
                }
            }
            return false;
        }

        private static string FindLocalBinaryDirectory(string startDir)
        {
            string[] candidates = new string[]
            {
                startDir,
                Path.Combine(startDir, "builds", "windows"),
                Path.GetFullPath(Path.Combine(startDir, "..", "..", "builds", "windows"))
            };
            foreach (string dir in candidates)
            {
                if (Directory.Exists(dir) &&
                    File.Exists(Path.Combine(dir, "aegis-hive.exe")) &&
                    File.Exists(Path.Combine(dir, "aegis-hive.pck")))
                {
                    return dir;
                }
            }
            return null;
        }

        private static string FindRepoRoot(string startDir)
        {
            DirectoryInfo cur = new DirectoryInfo(startDir);
            for (int i = 0; i < 4 && cur != null; i++)
            {
                if (File.Exists(Path.Combine(cur.FullName, "project.godot")))
                    return cur.FullName;
                cur = cur.Parent;
            }
            return null;
        }

        private static string FindGodotExecutable()
        {
            string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string userProfile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            string progFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);

            List<string> searchDirs = new List<string>
            {
                Path.Combine(localApp, "AegisHive", "godot"),
                Path.Combine(localApp, "Godot"),
                Path.Combine(userProfile, "Downloads", "Godot_v" + GodotVersion + "-stable_win64.exe"),
                Path.Combine(progFiles, "Godot")
            };

            foreach (string d in searchDirs)
            {
                if (!Directory.Exists(d)) continue;
                try
                {
                    string[] exes = Directory.GetFiles(d, "Godot*win64*.exe");
                    foreach (string exe in exes)
                    {
                        if (!exe.EndsWith("_console.exe", StringComparison.OrdinalIgnoreCase))
                            return exe;
                    }
                }
                catch { }
            }

            string pathEnv = Environment.GetEnvironmentVariable("PATH") ?? "";
            foreach (string p in pathEnv.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(p)) continue;
                try
                {
                    string c1 = Path.Combine(p.Trim(), "godot.exe");
                    if (File.Exists(c1)) return c1;
                    string c2 = Path.Combine(p.Trim(), "godot4.exe");
                    if (File.Exists(c2)) return c2;
                }
                catch { }
            }
            return null;
        }

        private void OnBrowseClick(object sender, EventArgs e)
        {
            using (FolderBrowserDialog fbd = new FolderBrowserDialog())
            {
                fbd.Description = "Выберите папку для установки Project: Aegis-Hive";
                fbd.SelectedPath = _txtInstallDir.Text;
                if (fbd.ShowDialog(this) == DialogResult.OK)
                {
                    _txtInstallDir.Text = fbd.SelectedPath;
                }
            }
        }

        private void OnInstallClick(object sender, EventArgs e)
        {
            if (_isInstalling) return;

            string targetDir = _txtInstallDir.Text.Trim();
            if (string.IsNullOrEmpty(targetDir))
            {
                MessageBox.Show(this, "Укажите папку установки.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            _isInstalling = true;
            _btnInstall.Enabled = false;
            _btnBrowse.Enabled = false;
            _txtInstallDir.Enabled = false;
            _progressBar.Value = 0;

            bool installVc = _chkInstallVc.Checked;
            bool installGodot = _chkInstallGodot.Checked;
            bool makeDesktop = _chkDesktopShortcut.Checked;
            bool makeStartMenu = _chkStartMenu.Checked;
            bool useOpenGl = _chkOpenGlMode.Checked;

            Thread worker = new Thread(delegate()
            {
                try
                {
                    PerformInstallation(targetDir, installVc, installGodot, makeDesktop, makeStartMenu, useOpenGl);
                    Ui(delegate
                    {
                        _progressBar.Value = 100;
                        _btnInstall.Text = "УСТАНОВЛЕНО";
                        _btnLaunch.Enabled = true;
                        AppendLog("=== УСТАНОВКА УСПЕШНО ЗАВЕРШЕНА ===");
                    });
                }
                catch (Exception ex)
                {
                    Ui(delegate
                    {
                        AppendLog("[ОШИБКА] " + ex.Message);
                        MessageBox.Show(this, "Ошибка установки:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                        _btnInstall.Enabled = true;
                        _btnBrowse.Enabled = true;
                        _txtInstallDir.Enabled = true;
                    });
                }
                finally
                {
                    _isInstalling = false;
                }
            });
            worker.IsBackground = true;
            worker.Start();
        }

        private void PerformInstallation(
            string targetDir,
            bool installVc,
            bool installGodot,
            bool makeDesktop,
            bool makeStartMenu,
            bool useOpenGl)
        {
            // Step 3: Optional Godot Engine 4.7.2 installation
            string godotExe = _detectedGodotPath;
            if (installGodot && string.IsNullOrEmpty(godotExe))
            {
                string godotDir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "AegisHive",
                    "godot"
                );
                Directory.CreateDirectory(godotDir);
                string godotZip = Path.Combine(Path.GetTempPath(), "Godot_v" + GodotVersion + "-stable_win64.exe.zip");
                AppendLog("Загрузка Godot Engine " + GodotVersion + " (Win64)...");
                DownloadFileWithProgress(GodotWin64Url, godotZip, 65, 85);
                AppendLog("Распаковка Godot Engine в " + godotDir + "...");
                ExtractZipOverwrite(godotZip, godotDir);
                try { File.Delete(godotZip); } catch { }
                godotExe = FindGodotExecutable();
                AppendLog("[OK] Godot Engine " + GodotVersion + " установлен: " + godotExe);
            }
            const string installerName = "AegisHive-Setup-x64.exe";
            string exeDir = AppDomain.CurrentDomain.BaseDirectory;
            string installer = Path.Combine(exeDir, installerName);
            if (!File.Exists(installer) && !string.IsNullOrEmpty(_repoRootDir))
                installer = Path.Combine(_repoRootDir, "builds", "installer", installerName);

            string temporaryInstaller = null;
            try
            {
                if (!File.Exists(installer))
                {
                    temporaryInstaller = Path.Combine(Path.GetTempPath(), "aegis-" + Guid.NewGuid() + ".exe");
                    installer = temporaryInstaller;
                    DownloadFileWithProgress(OfflineInstallerUrl, installer, 5, 85);
                }
                var tasks = new List<string>();
                if (installVc) tasks.Add("vcredist");
                if (makeDesktop) tasks.Add("desktopicon");
                string args = "/SILENT /CURRENTUSER /NORESTART /DIR=\"" + Path.GetFullPath(targetDir) +
                    "\" /TASKS=\"" + string.Join(",", tasks) + "\"" +
                    (makeStartMenu ? "" : " /NOICONS") + (useOpenGl ? " /OPENGL=1" : "");
                RunProcessWait(installer, args);
                _installedExePath = Path.Combine(targetDir, "aegis-hive.exe");
            }
            finally
            {
                if (temporaryInstaller != null && File.Exists(temporaryInstaller)) File.Delete(temporaryInstaller);
            }
            SetProgress(98);
        }

        private void OnLaunchClick(object sender, EventArgs e)
        {
            if (string.IsNullOrEmpty(_installedExePath) || !File.Exists(_installedExePath))
                return;

            try
            {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = _installedExePath;
                if (_installedExePath.EndsWith("aegis-hive.exe", StringComparison.OrdinalIgnoreCase))
                {
                    psi.WorkingDirectory = Path.GetDirectoryName(_installedExePath);
                    psi.Arguments = _chkOpenGlMode.Checked ? "--rendering-driver opengl3" : "";
                }
                else if (!string.IsNullOrEmpty(_repoRootDir))
                {
                    psi.WorkingDirectory = _repoRootDir;
                    psi.Arguments = "--path \"" + _repoRootDir + "\"" + (_chkOpenGlMode.Checked ? " --rendering-driver opengl3" : "");
                }
                Process.Start(psi);
                Close();
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "Не удалось запустить игру:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }

        private void DownloadFileWithProgress(string url, string destPath, int startPct, int endPct)
        {
            ManualResetEvent done = new ManualResetEvent(false);
            Exception downloadErr = null;
            using (WebClient wc = new WebClient())
            {
                wc.Headers.Add("User-Agent", "AegisHive-Setup/" + AppVersion);
                wc.DownloadProgressChanged += delegate(object s, DownloadProgressChangedEventArgs ev)
                {
                    int pct = startPct + (int)((endPct - startPct) * (ev.ProgressPercentage / 100.0));
                    SetProgress(pct);
                };
                wc.DownloadFileCompleted += delegate(object s, System.ComponentModel.AsyncCompletedEventArgs ev)
                {
                    downloadErr = ev.Error;
                    done.Set();
                };
                wc.DownloadFileAsync(new Uri(url), destPath);
                done.WaitOne();
            }
            if (downloadErr != null)
                throw new Exception("Не удалось скачать файл (" + url + "): " + downloadErr.Message, downloadErr);
        }

        private static void ExtractZipOverwrite(string zipPath, string destDir)
        {
            using (ZipArchive archive = ZipFile.OpenRead(zipPath))
            {
                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    string outPath = Path.Combine(destDir, entry.FullName);
                    if (string.IsNullOrEmpty(entry.Name))
                    {
                        Directory.CreateDirectory(outPath);
                        continue;
                    }
                    Directory.CreateDirectory(Path.GetDirectoryName(outPath));
                    entry.ExtractToFile(outPath, true);
                }
            }
        }

        private static void RunProcessWait(string file, string args)
        {
            ProcessStartInfo psi = new ProcessStartInfo(file, args);
            psi.UseShellExecute = true;
            using (Process p = Process.Start(psi))
            {
                if (p == null) throw new IOException("Не удалось запустить установщик.");
                p.WaitForExit();
                if (p.ExitCode != 0) throw new IOException("Код завершения установщика: " + p.ExitCode);
            }
        }

        private void Ui(Action action)
        {
            if (InvokeRequired)
                BeginInvoke(action);
            else
                action();
        }

        private void SetProgress(int value)
        {
            int clamped = Math.Max(0, Math.Min(100, value));
            Ui(delegate { _progressBar.Value = clamped; });
        }

        private void AppendLog(string msg)
        {
            Ui(delegate
            {
                _txtLog.AppendText("[" + DateTime.Now.ToString("HH:mm:ss") + "] " + msg + Environment.NewLine);
            });
        }
    }
}
