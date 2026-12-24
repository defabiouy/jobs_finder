@{
    GeminiApiKey   = "" # "TU_API_KEY_DE_GEMINI"  -> https://aistudio.google.com/api-keys
    RapidApiKey    = "" # Opcional: agrega tu key de RapidAPI si quieres activar JSearch
					 # -> https://rapidapi.com/console/12519753/applications -> default aplication: key...
    UseJSearch     = $true
    MinScoreToSave = 5

    ProfilePath    = ".\perfil_it.md"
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
            Uri            = "https://jobicy.com/api/v2/remote-jobs?count=50&tag=security"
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
            Uri            = "https://jobicy.com/api/v2/remote-jobs?count=50&tag=develop"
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
        "security",
        "cybersecurity",
        "infosec",
        "soc",
        "siem",
        "xdr",
        "edr",
        "iam",
        "identity",
        "entra",
        "active directory",
        "defender",
        "incident response",
        "threat",
        "vulnerability",
        "compliance",
        "grc",
        "devsecops",
        "pki",
        "certificate",
        "firewall",
        "fortigate",
        "qradar"
    )
	
	ExcludeKeywords = @(
        "frontend",
        "react",
        "angular",
        "vue",
        "ios",
        "android",
        "mobile",
        "account executive",
        "sdr",
        "bdr",
        "sales",
        "recruiter",
        "accountant",
        "nurse",
        "therapist",
        "psychologist",
        "coach",
        "wellness"
    )

    JSearchQueries = @(
        "remote cybersecurity analyst",
        "remote information security engineer",
        "remote SOC analyst",
        "remote IAM active directory entra"
    )
}