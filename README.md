Skrypty ułatwiające pracę z systemem MINIX w WSL2 podczas laboratorium SOI

### Wymagania

- Windows z [WSL2](https://learn.microsoft.com/en-us/windows/wsl/install) i dystrybucją Linuxa
- [CLion](https://www.jetbrains.com/clion/download/?section=windows) (dla ułatwienia modyfikacji plików)

### Setup

W terminalu WSL przejdź do katalogu projektu i uruchom:

```bash
bash setup.sh
```

### Najważniejsze funkcje

- Uruchomienie MINIXa w QEMU (przed startem tworzona jest automatyczna kopia obrazu)
- Tworzenie kopii zapasowej oraz przywracanie zapisanej kopii lub czystego obrazu
- Eksport zmienionych plików do archiwum i kopiowanie obrazu na inny nośnik
- Dostęp do plików minixa z katalogu projektu (odpowiednio w `data/minix203/root` i `data/minix3-x86/root`)
- Otwieranie projektu w CLionie

### Praca w CLionie

Gdy obraz jest zamontowany, jego pliki można przeglądać i edytować w CLionie:

![Pliki projektu MINIX widoczne w CLionie](resources/clion_wsl.jpeg)

Przy uruchamianiu QEMU obraz jest odmontowywany, więc zmiany wprowadzane w CLionie podczas pracy systemu nie trafią do obrazu. Po zamknięciu QEMU obraz zostaje ponownie zamontowany. Wybierz wtedy `File > Reload All from Disk`, aby odświeżyć widok CLiona:

![Odświeżenie plików z dysku w CLionie](resources/reload.jpeg)

---
Projekt jest rozwinięciem repozytorium [peku33/minix-toolkit](https://github.com/peku33/minix-toolkit)
Podczas pracy używałam [Junie](https://junie.jetbrains.com) od JetBrains