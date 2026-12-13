# Project presentation

Open `Ecommerce_Sales_Pipeline_Presentation.pptx` in Microsoft PowerPoint or a compatible viewer.
The deck contains editable charts, speaker notes, the team names and IDs, and a clickable link to
the source repository.

Before the live demonstration, start the saved services:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\demo.ps1 open
```

For a fresh machine, follow the root `README.md`: copy `.env.example`, download the nine official
Olist CSV files into `data/raw`, and run `scripts/demo.ps1 start`. Raw source files and passwords
are intentionally not committed.

The complete speaking order and browser/database checklist are in `docs/PRESENTATION_GUIDE.md`.
