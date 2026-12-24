@{
    GeminiApiKey   = "" # "TU_API_KEY_DE_GEMINI"  -> https://aistudio.google.com/api-keys
    RapidApiKey    = "" # Opcional: agrega tu key de RapidAPI si quieres activar JSearch https://rapidapi.com/
    UseJSearch     = $true
    MinScoreToSave = 5

    ProfilePath    = ".\perfil_coach.md"
    SeenJobsPath   = ".\seen_jobs.json"
    OutputCsvPath  = ".\ofertas_recomendadas.csv"
	OutputHtmlPath = ".\ofertas_recomendadas.html"

    RssFeeds       = @(
        "https://weworkremotely.com/remote-jobs.rss",
        "https://weworkremotely.com/categories/remote-customer-support-jobs.rss"
    )
	
	JsonApis = @(
        @{
            Name           = "Arbeitnow"
            Uri            = "https://www.arbeitnow.com/api/job-board-api"
            ItemsPathParts = @("data")
            IdProp         = "slug"
            TitleProp      = "title"
            CompanyProp    = "company_name"
            LocationProp   = "location"
            DescProp       = "description"
            LinkProp       = "url"
        },
        @{
            Name           = "Jobicy"
            Uri            = "https://jobicy.com/api/v2/remote-jobs?count=50&tag=coach"
            ItemsPathParts = @("jobs")
            IdProp         = "id"
            TitleProp      = "jobTitle"
            CompanyProp    = "companyName"
            LocationProp   = "jobGeo"
            DescProp       = "jobDescription"
            LinkProp       = "url"
        },
		@{
            Name           = "Jobicy"
            Uri            = "https://jobicy.com/api/v2/remote-jobs?count=50&tag=wellness"
            ItemsPathParts = @("jobs")
            IdProp         = "id"
            TitleProp      = "jobTitle"
            CompanyProp    = "companyName"
            LocationProp   = "jobGeo"
            DescProp       = "jobDescription"
            LinkProp       = "url"
        },
		@{
			Name           = "Himalayas"
			Uri            = "https://himalayas.app/jobs/api?limit=100"
			ItemsPathParts = @("jobs")
			IdProp         = "guid"
			TitleProp      = "title"
			CompanyProp    = "companyName"
			LocationProp   = "locationRestrictions"
			DescProp       = "description"
			LinkProp       = "applicationLink"
		}
    )
	
	UpworkRssFeeds = @(
        # Pega aquí las URLs XML de tu generador RSS / RSSHub para Upwork, por ejemplo:
        # "https://tu-feed-rss-upwork-wellness-coach.xml",
        # "https://tu-feed-rss-upwork-life-coach.xml"
		#"https://www.upwork.com/nx/search/jobs/?q=wellness%20coach&sort=recency"
		"https://politepaul.com/fd/rISvIgTTRiAd.xml"
    )
	
	UseFreeApis    = $true

    IncludeKeywords = @(
        "adhd coach",
		"life coach",
        "wellness coach",
        "health coach",
        "accountability coach",
        "habit coach",
        "mindset coach",
        "care coach",
        "lifestyle coach",
		"life coach",
        "mental health",
        "member success",
		"accountability",
		"habit",
		"mindset",
		"member success",
		"client success",
		"care specialist",
		"behavior change",
		"wellbeing"
    )
	
	ExcludeKeywords = @(
        "developer",
        "engineer",
        "software",
        "frontend",
        "backend",
        "full-stack",
        "fullstack",
        "devops",
        "architect",
        "data scientist",
        "analyst",
        "designer",
        "ux",
        "ui",
        "sales",
        "sdr",
        "bdr",
        "account executive",
        "recruiter",
        "accountant",
        "nurse",
        "physician",
        "therapist",
        "psychologist",
        "psychiatrist"
    )

    JSearchQueries = @(
        "remote life coach",
        "remote wellness coach",
        "remote habit accountability coach",
        "remote member care specialist"
    )
}