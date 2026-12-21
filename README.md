REMOTE JOB COLLECTOR FOR AI (CollectJobsForAI.ps1)
================================================================================



DESCRIPTION

--------------------------------------------------------------------------------

This PowerShell Windows Forms GUI application automatically collects remote job postings from multiple sources (RSS feeds, JSON APIs, and optionally RapidAPI's JSearch). It applies title-based keyword pre-filtering, deduplicates results, and exports them into both a JSON backup and a structured Markdown (.md) file.

The generated Markdown file includes your candidate profile, all collected job postings, and pre-built evaluation instructions so you can upload it directly to any AI assistant for scoring and application drafting.





CONFIGURING THE .psd1 FILE

--------------------------------------------------------------------------------

- On line 2 of the .psd1 file, set your RapidAPI API key (line 3 contains the URL where you can find/obtain it).
- You do NOT need to configure a Gemini API key.
- Inside "JsonApis", customize the search parameters with your basic keywords.
- In the following lists, set the terms to include or exclude from your searches:
    * IncludeKeywords
    * ExcludeKeywords
    * JSearchQueries



CONFIGURING THE .md PROFILE FILE
--------------------------------------------------------------------------------

- The .md file contains your candidate profile information (skills, experience, languages, location/timezone, and any dealbreakers).



SETTING UP AND USING "BUSCADOR" (SHORTCUT)
--------------------------------------------------------------------------------

"Buscador" is a shortcut to launch CollectJobsForAI.ps1 without having to run it from a PowerShell console.

Before using it for the first time:

1. Right-click on "Buscador" -> Properties.
2. In the "Target" field, replace the text with:

   C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\<<...>>\buscador_jobs\CollectJobsForAI.ps1"

3. Make sure to update the path after -File to the exact location where your CollectJobsForAI.ps1 script is stored.
4. Save the changes (click OK).

--------------------------------------------------------------------------------
Running the tool:
1. Double-click "Buscador" to open the script's window.
2. Select your profile (.md), configuration (.psd1), and output language.
3. Check both checkboxes ("Incluir JSearch (RapidAPI)" and "Ignorar seen_jobs.json (traer todas)").
4. Click the blue button "Recolectar ofertas".
5. The black log window will display the searches as they run and report at the end whether any job postings were found.
6. If jobs are found, the "Abrir archivo .md" button will be enabled so you can open the generated Markdown file.
7. Upload that .md file to any AI assistant and simply type "analyze this" (or "analyze this") — all the evaluation instructions are already included inside the file.

