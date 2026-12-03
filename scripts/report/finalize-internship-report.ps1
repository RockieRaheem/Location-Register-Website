param(
    [Parameter(Mandatory = $true)]
    [string]$InputPath,

    [Parameter(Mandatory = $true)]
    [string]$OutputDocx,

    [Parameter(Mandatory = $true)]
    [string]$OutputPdf,

    [Parameter(Mandatory = $true)]
    [string]$AssetsDirectory
)

$ErrorActionPreference = 'Stop'

function Get-CleanParagraphText {
    param($Paragraph)

    return ((($Paragraph.Range.Text -replace "`r", '') -replace ([string][char]7), '')).Trim()
}

function Get-ExactParagraph {
    param($Document, [string]$Text)

    foreach ($paragraph in $Document.Paragraphs) {
        if ((Get-CleanParagraphText $paragraph) -ceq $Text) {
            return $paragraph
        }
    }

    throw "Paragraph not found: $Text"
}

function Set-ExactParagraphText {
    param($Document, [string]$CurrentText, [string]$ReplacementText)

    $paragraph = Get-ExactParagraph $Document $CurrentText
    $range = $paragraph.Range.Duplicate
    $range.End = $range.End - 1
    $range.Text = $ReplacementText
}

function Capture-Paragraphs {
    param($Document, [int]$First, [int]$Last)

    $captured = @()
    for ($index = $First; $index -le $Last; $index++) {
        $paragraph = $Document.Paragraphs.Item($index)
        $text = Get-CleanParagraphText $paragraph
        if ($text) {
            $captured += [pscustomobject]@{
                Style = [string]$paragraph.Range.Style.NameLocal
                Text  = $text
            }
        }
    }

    return $captured
}

function Write-ReportParagraph {
    param($Selection, $Document, [string]$Style, [string]$Text, [int]$Alignment = -1)

    $Selection.Style = $Document.Styles.Item($Style)
    if ($Alignment -ge 0) {
        $Selection.ParagraphFormat.Alignment = $Alignment
    }
    $Selection.TypeText($Text)
    $Selection.TypeParagraph()
}

function Add-ReportImage {
    param($Selection, $Document, [string]$Path, [string]$Caption, [single]$MaximumWidth = 450)

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Report image not found: $Path"
    }

    $Selection.Style = $Document.Styles.Item('Normal')
    $Selection.ParagraphFormat.Alignment = 1
    $shape = $Selection.InlineShapes.AddPicture($Path, $false, $true)
    $shape.LockAspectRatio = -1
    if ($shape.Width -gt $MaximumWidth) {
        $shape.Width = $MaximumWidth
    }
    $Selection.SetRange($shape.Range.End, $shape.Range.End)
    $Selection.TypeParagraph()
    Write-ReportParagraph $Selection $Document 'Caption' $Caption 1
}

function Write-CapturedBlock {
    param($Selection, $Document, $Items, [hashtable]$CaptionImages)

    foreach ($item in $Items) {
        if ($item.Text -eq '/') {
            continue
        }

        if ($CaptionImages.ContainsKey($item.Text)) {
            $image = $CaptionImages[$item.Text]
            Add-ReportImage $Selection $Document $image.Path $item.Text $image.Width
            continue
        }

        $style = if ($item.Style -like 'Heading 1*') {
            'Heading 1'
        }
        elseif ($item.Style -like 'Heading 2*') {
            'Heading 2'
        }
        elseif ($item.Style -like 'Heading 3*') {
            'Heading 3'
        }
        elseif ($item.Style -eq 'Caption') {
            'Caption'
        }
        else {
            'Normal'
        }

        Write-ReportParagraph $Selection $Document $style $item.Text
    }
}

function Insert-CapturedBlockBefore {
    param($Document, $Word, [string]$Marker, $Items, [hashtable]$CaptionImages = @{})

    $paragraph = Get-ExactParagraph $Document $Marker
    $Word.Selection.SetRange($paragraph.Range.Start, $paragraph.Range.Start)
    Write-CapturedBlock $Word.Selection $Document $Items $CaptionImages
}

function Insert-TextBlockBefore {
    param($Document, $Word, [string]$Marker, $Items)

    $paragraph = Get-ExactParagraph $Document $Marker
    $Word.Selection.SetRange($paragraph.Range.Start, $paragraph.Range.Start)
    foreach ($item in $Items) {
        Write-ReportParagraph $Word.Selection $Document $item.Style $item.Text
    }
}

function Replace-MarkerWithContents {
    param($Document, [string]$Marker, [bool]$UseHeadings, [string]$AddedStyles = '')

    $paragraph = Get-ExactParagraph $Document $Marker
    $start = $paragraph.Range.Start
    $range = $paragraph.Range.Duplicate
    $range.End = $range.End - 1
    $range.Text = ''
    $insertion = $Document.Range($start, $start)

    if ($UseHeadings) {
        [void]$Document.TablesOfContents.Add(
            $insertion,
            $true,
            1,
            3,
            $false,
            'C',
            $true,
            $true,
            '',
            $true,
            $true,
            $true
        )
    }
    else {
        [void]$Document.TablesOfContents.Add(
            $insertion,
            $false,
            1,
            1,
            $false,
            'C',
            $true,
            $true,
            $AddedStyles,
            $true,
            $true,
            $false
        )
    }
}

if (-not (Test-Path -LiteralPath $InputPath)) {
    throw "Input report not found: $InputPath"
}

$requiredImages = @(
    'landing page.png',
    'uganda map.png',
    'API Service Clients.png',
    'location database.png',
    'API CODE.png'
)
foreach ($imageName in $requiredImages) {
    $imagePath = Join-Path $AssetsDirectory $imageName
    if (-not (Test-Path -LiteralPath $imagePath)) {
        throw "Required image not found: $imagePath"
    }
}

Copy-Item -LiteralPath $InputPath -Destination $OutputDocx -Force

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0

try {
    $document = $word.Documents.Open($OutputDocx)

    if ((Get-CleanParagraphText $document.Paragraphs.Item(61)) -ne 'TABLE OF CONTENTS') {
        throw 'Unexpected report structure at paragraph 61.'
    }
    if ((Get-CleanParagraphText $document.Paragraphs.Item(284)) -ne 'CHAPTER ONE: BACKGROUND TO THE INTERNSHIP EXERCISE') {
        throw 'Unexpected report structure at paragraph 284.'
    }

    # Preserve the completed additions before removing the damaged contents block.
    $locationBackground = Capture-Paragraphs $document 128 133
    $scopeExpansion = Capture-Paragraphs $document 136 138
    $locationDevelopment = Capture-Paragraphs $document 157 205
    $businessVisits = Capture-Paragraphs $document 206 211
    $additionalTechnicalSkills = Capture-Paragraphs $document 216 220
    $businessSkills = Capture-Paragraphs $document 222 225
    $locationChallenges = Capture-Paragraphs $document 230 237
    $challengeResponses = Capture-Paragraphs $document 240 242

    $damagedStart = $document.Paragraphs.Item(61).Range.Start
    $bodyStart = $document.Paragraphs.Item(284).Range.Start
    [void]$document.Range($damagedStart, $bodyStart).Delete()

    $legacyTitle = Get-ExactParagraph $document 'Development and Improvement of the Duqact Business Management System'
    [void]$legacyTitle.Range.Delete()

    # Rebuild the preliminary navigation pages.
    $chapterOne = Get-ExactParagraph $document 'CHAPTER ONE: BACKGROUND TO THE INTERNSHIP EXERCISE'
    $word.Selection.SetRange($chapterOne.Range.Start, $chapterOne.Range.Start)
    Write-ReportParagraph $word.Selection $document 'Heading 1' 'TABLE OF CONTENTS'
    Write-ReportParagraph $word.Selection $document 'Normal' '[[TOC]]'
    Write-ReportParagraph $word.Selection $document 'Heading 1' 'LIST OF FIGURES'
    Write-ReportParagraph $word.Selection $document 'Normal' '[[LOF]]'
    Write-ReportParagraph $word.Selection $document 'Heading 1' 'LIST OF ABBREVIATIONS AND ACRONYMS'

    $abbreviations = @(
        @('API', 'Application Programming Interface'),
        @('CI/CD', 'Continuous Integration and Continuous Delivery or Deployment'),
        @('EC', 'Electoral Commission'),
        @('GIS', 'Geographic Information System'),
        @('ICT', 'Information and Communication Technology'),
        @('JSON', 'JavaScript Object Notation'),
        @('POS', 'Point of Sale'),
        @('QA', 'Quality Assurance'),
        @('RBAC', 'Role-Based Access Control'),
        @('SQL', 'Structured Query Language'),
        @('UI', 'User Interface'),
        @('UX', 'User Experience'),
        @('WCAG', 'Web Content Accessibility Guidelines')
    )
    $table = $document.Tables.Add($word.Selection.Range, $abbreviations.Count + 1, 2)
    $table.Style = 'Table Grid'
    $table.Cell(1, 1).Range.Text = 'Term'
    $table.Cell(1, 2).Range.Text = 'Meaning'
    $table.Rows.Item(1).Range.Bold = -1
    for ($row = 0; $row -lt $abbreviations.Count; $row++) {
        $table.Cell($row + 2, 1).Range.Text = $abbreviations[$row][0]
        $table.Cell($row + 2, 2).Range.Text = $abbreviations[$row][1]
    }
    $table.Columns.Item(1).PreferredWidth = 90
    $word.Selection.SetRange($table.Range.End, $table.Range.End)
    $word.Selection.TypeParagraph()

    # Integrate the Location Register into the organisation and project background.
    Set-ExactParagraphText $document '1.1.2 Software engineering context' '1.1.3 Software Engineering Context'
    Insert-CapturedBlockBefore $document $word '1.1.3 Software Engineering Context' $locationBackground
    Insert-CapturedBlockBefore $document $word '1.3 Intern-Supervisor and Team Relationship' $scopeExpansion

    $datePassage = 'The code review supplied with this report was completed on 21 November 2025 according to its cover page. That date does not align with the stated 2026 internship period, so the document is used here as an earlier technical record rather than described as having been first produced during July to November 2026. Its findings were the basis for the improvement work described by me, but dates and the implementation history should be checked against the actual project records before formal submission.'
    Set-ExactParagraphText $document $datePassage 'The supporting copy of the component review is dated 21 November 2025. It is treated in this report as an earlier technical record that informed the 2026 improvement work, rather than as evidence that the review was first produced during the placement.'

    # Renumber the existing Duqact material and insert the second product contribution.
    Set-ExactParagraphText $document '2.4 Duqact Screens and Their Relevance to the Work' '2.6 Duqact User Interface Evidence'
    Set-ExactParagraphText $document '2.5 Internship Experiences' '2.7 Internship Experiences'
    Set-ExactParagraphText $document '2.6 Lessons Learned and Skills Acquired' '2.8 Lessons Learned and Skills Acquired'
    Set-ExactParagraphText $document '2.6.1 Technical skills' '2.8.1 Technical Skills'
    Set-ExactParagraphText $document '2.6.2 Professional and personal skills' '2.8.2 Professional and Personal Skills'

    $locationImages = @{
        'Figure 8: Africa-wide Location Register analytics dashboard used for country exploration. Screenshot captured during report preparation.' = @{
            Path = Join-Path $AssetsDirectory 'landing page.png'
            Width = 455
        }
        'Figure 9: Uganda administrative map showing district and city boundaries and an active-shop marker. Screenshot captured during report preparation.' = @{
            Path = Join-Path $AssetsDirectory 'uganda map.png'
            Width = 440
        }
        'Figure 10: Service-client administration showing geographic boundaries, permission scopes, usage limits and revocation. Credential values are masked.' = @{
            Path = Join-Path $AssetsDirectory 'API Service Clients.png'
            Width = 455
        }
    }
    Insert-CapturedBlockBefore $document $word '2.6 Duqact User Interface Evidence' $locationDevelopment $locationImages
    Insert-CapturedBlockBefore $document $word '2.6 Duqact User Interface Evidence' $businessVisits
    Insert-CapturedBlockBefore $document $word '2.8.2 Professional and Personal Skills' $additionalTechnicalSkills
    Insert-CapturedBlockBefore $document $word 'CHAPTER THREE: CHALLENGES TO THE INTERNSHIP EXERCISE' $businessSkills

    # Add the Location Register challenges and the evidence-based responses used.
    Insert-CapturedBlockBefore $document $word '3.3 Personal Challenges' $locationChallenges
    Insert-CapturedBlockBefore $document $word 'CHAPTER FOUR: CONCLUSIONS AND RECOMMENDATIONS' $challengeResponses

    Set-ExactParagraphText $document 'This chapter summarises what I gained from the internship and presents recommendations that could improve future software engineering placements and the continued development of Duqact.' 'This chapter summarises what I gained from the internship and presents recommendations for the continued development of Duqact, the Location Register platform and future software engineering placements.'

    $conclusionAdditions = @(
        [pscustomobject]@{ Style = 'Normal'; Text = 'The Location Register broadened the internship from application maintenance to platform design. It required me to think about administrative hierarchies, stable reference identifiers, source provenance, database integrity, map visualisation and controlled access to data through an API. The work demonstrated that useful geographic software depends on trustworthy records and clear access rules, not only on an attractive map.' },
        [pscustomobject]@{ Style = 'Normal'; Text = 'Uganda was the first detailed implementation, while the data model was designed to accommodate the different hierarchy names and sequences used by other countries. I learned to preserve uncertain records for review instead of presenting assumptions as verified data. This was important both for the public interface and for external systems consuming the API.' },
        [pscustomobject]@{ Style = 'Normal'; Text = 'Accompanying the Chief Executive Officer on two organisational visits also helped me understand how technical work is translated into a business presentation. I saw the value of explaining a product through the problem it solves, demonstrating a clear workflow and responding carefully to questions from a prospective user or partner.' }
    )
    Insert-TextBlockBefore $document $word '4.2 Recommendations' $conclusionAdditions

    $satesoftRecommendations = @(
        [pscustomobject]@{ Style = 'Normal'; Text = 'For the Location Register, I recommend maintaining a formal data-governance process. Every published administrative record should retain its source, edition and verification status, while changes to names, hierarchy paths, leadership records and boundaries should remain auditable. Candidate or unmatched records should be reviewed before they are made authoritative.' },
        [pscustomobject]@{ Style = 'Normal'; Text = 'The company should continue treating the relational registry as a controlled source of truth while Firebase services are introduced for human authentication and selected application functions. Any migration should be staged, tested and documented so that account management and location integrity do not become dependent on informal manual steps.' },
        [pscustomobject]@{ Style = 'Normal'; Text = 'External API access should follow least-privilege principles. Service clients should receive only the countries, hierarchy roots and functional scopes required for their work, together with appropriate expiry dates, quotas and revocation controls. Maps should always retain a usable hierarchy or list view for locations whose verified geometry is not yet available.' }
    )
    Insert-TextBlockBefore $document $word '4.2.2 Recommendations to the University' $satesoftRecommendations

    $universityRecommendation = @(
        [pscustomobject]@{ Style = 'Normal'; Text = 'Where host organisations permit it, students should also be exposed to product demonstrations, client meetings or supervised pitches. This experience helps a student connect software requirements and interface decisions to the language, concerns and expectations of the people for whom a product is being developed.' }
    )
    Insert-TextBlockBefore $document $word '4.2.3 Recommendations to the School of Computing and Engineering' $universityRecommendation

    $studentRecommendation = @(
        [pscustomobject]@{ Style = 'Normal'; Text = 'Students working with public or administrative data should record the source and date of every dataset, keep uncertain matches separate from verified records and avoid filling gaps through assumption. They should also use any opportunity to observe how a product is explained to users, because technical quality and clear communication support each other.' }
    )
    Insert-TextBlockBefore $document $word 'REFERENCES' $studentRecommendation

    # Replace the reference list with the sources actually used in the report.
    $references = Get-ExactParagraph $document 'REFERENCES'
    $appendices = Get-ExactParagraph $document 'APPENDICES'
    [void]$document.Range($references.Range.End, $appendices.Range.Start).Delete()
    $word.Selection.SetRange($references.Range.End, $references.Range.End)
    $referenceEntries = @(
        'Electoral Commission Uganda. (2022–2025). Administrative and electoral-area source documents supplied for the Location Register data review.',
        'Google Firebase. (n.d.). Firebase Authentication documentation. https://firebase.google.com/docs/auth',
        'Kamwanga, R. (2025). Code Review Findings – Component Files Analysis Report: Duqact. Unpublished technical report supplied as supporting material.',
        'Location Register project repository. (2026). Database migrations, API routes, validation scripts and user-interface source files. Unpublished software project.',
        'Location Register interface screenshots. (2026). Five project screenshots supplied by the author for documentation.',
        'Satesoft. (n.d.). Duqact product information and official company website. https://satesoft.com/',
        'Duqact application screenshots. (2026). Nine screenshots supplied by the author for documentation.'
    )
    foreach ($entry in $referenceEntries) {
        Write-ReportParagraph $word.Selection $document 'Normal' $entry
    }

    Set-ExactParagraphText $document 'The original Code Review Findings report is a separate 23-page document. Its reported findings are summarised below. Attach the full document as supporting evidence if authorised by Satesoft.' 'The separate Code Review Findings document contains 23 pages. Its reported findings are summarised below; the full document may be submitted as supporting evidence where Satesoft authorises its inclusion.'
    Set-ExactParagraphText $document 'Important source note: The review PDF says “Date Completed: November 21, 2025”. Confirm this date against the internship timeline before submitting the final report.' 'Source note: The supporting review records “Date Completed: November 21, 2025”. It is retained as an earlier technical record and is not presented as work first produced during the July–November 2026 placement.'

    # Add technical evidence from the Location Register project and an evidence note.
    $documentEnd = $document.Content.End - 1
    $word.Selection.SetRange($documentEnd, $documentEnd)
    Write-ReportParagraph $word.Selection $document 'Heading 2' 'Appendix III: Location Register Technical Evidence'
    Write-ReportParagraph $word.Selection $document 'Normal' 'The following extracts document the structure and validation work behind the Location Register. They are included to show how the visible maps and service-client controls were supported by database and API engineering.'
    Add-ReportImage $word.Selection $document (Join-Path $AssetsDirectory 'location database.png') 'Figure A3: Location registry SQL migration defining country-specific hierarchy levels.' 455
    Write-ReportParagraph $word.Selection $document 'Normal' 'The migration creates a country table and a configurable hierarchy-level table instead of assuming that every country follows Uganda''s terminology. Constraints protect unique country codes, level order and machine-readable metadata.'
    Add-ReportImage $word.Selection $document (Join-Path $AssetsDirectory 'API CODE.png') 'Figure A4: Automated validation of scoped API service credentials.' 455
    Write-ReportParagraph $word.Selection $document 'Normal' 'The validation script uses an isolated in-memory database and test fixtures. It checks service-client creation, credential format and hashing, functional permissions, geographic restrictions, quotas, expiry and revocation without using a production key or altering the working registry.'
    Write-ReportParagraph $word.Selection $document 'Heading 2' 'Appendix IV: Evidence and Confidentiality Note'
    Write-ReportParagraph $word.Selection $document 'Normal' 'The Duqact and Location Register screenshots in this report are used as project evidence. Demonstration values visible in an interface are not presented as independently verified production statistics. Service credentials are masked, and no reusable secret is reproduced in the report.'
    Write-ReportParagraph $word.Selection $document 'Normal' 'The two organisations visited with the Chief Executive Officer are not named because their identities, meeting dates and outcomes were not supplied for confirmation. The report therefore records only the learning experience that can be stated accurately.'
    Write-ReportParagraph $word.Selection $document 'Normal' 'Where official administrative sources or map boundaries did not agree, the Location Register work retained source metadata and review status. The report does not claim that every African country is complete or that every Uganda boundary has already been reconciled.'

    # Remove stray slash characters placed beside the original embedded figures.
    for ($index = $document.Paragraphs.Count; $index -ge 1; $index--) {
        $paragraph = $document.Paragraphs.Item($index)
        if ((Get-CleanParagraphText $paragraph) -eq '/') {
            $searchRange = $paragraph.Range.Duplicate
            $searchRange.Find.ClearFormatting()
            $searchRange.Find.Text = '/'
            if ($searchRange.Find.Execute()) {
                [void]$searchRange.Delete()
            }
        }
    }

    # Apply a restrained academic style throughout the report.
    $document.PageSetup.PaperSize = 7
    $document.PageSetup.TopMargin = 72
    $document.PageSetup.BottomMargin = 72
    $document.PageSetup.LeftMargin = 72
    $document.PageSetup.RightMargin = 72

    $normal = $document.Styles.Item('Normal')
    $normal.Font.Name = 'Times New Roman'
    $normal.Font.Size = 12
    $normal.Font.Color = 0
    $normal.ParagraphFormat.Alignment = 3
    $normal.ParagraphFormat.LineSpacingRule = 1
    $normal.ParagraphFormat.SpaceAfter = 6
    $normal.ParagraphFormat.WidowControl = -1

    $heading1 = $document.Styles.Item('Heading 1')
    $heading1.Font.Name = 'Times New Roman'
    $heading1.Font.Size = 14
    $heading1.Font.Bold = -1
    $heading1.Font.Color = 0
    $heading1.ParagraphFormat.Alignment = 1
    $heading1.ParagraphFormat.PageBreakBefore = -1
    $heading1.ParagraphFormat.KeepWithNext = -1
    $heading1.ParagraphFormat.SpaceBefore = 0
    $heading1.ParagraphFormat.SpaceAfter = 12

    $heading2 = $document.Styles.Item('Heading 2')
    $heading2.Font.Name = 'Times New Roman'
    $heading2.Font.Size = 13
    $heading2.Font.Bold = -1
    $heading2.Font.Color = 0
    $heading2.ParagraphFormat.Alignment = 0
    $heading2.ParagraphFormat.KeepWithNext = -1
    $heading2.ParagraphFormat.SpaceBefore = 12
    $heading2.ParagraphFormat.SpaceAfter = 6

    $heading3 = $document.Styles.Item('Heading 3')
    $heading3.Font.Name = 'Times New Roman'
    $heading3.Font.Size = 12
    $heading3.Font.Bold = -1
    $heading3.Font.Color = 0
    $heading3.ParagraphFormat.Alignment = 0
    $heading3.ParagraphFormat.KeepWithNext = -1
    $heading3.ParagraphFormat.SpaceBefore = 9
    $heading3.ParagraphFormat.SpaceAfter = 4

    $caption = $document.Styles.Item('Caption')
    $caption.Font.Name = 'Times New Roman'
    $caption.Font.Size = 10
    $caption.Font.Italic = -1
    $caption.Font.Color = 0
    $caption.ParagraphFormat.Alignment = 1
    $caption.ParagraphFormat.LineSpacingRule = 0
    $caption.ParagraphFormat.SpaceAfter = 8
    $caption.ParagraphFormat.KeepWithNext = 0

    foreach ($tocStyleName in @('TOC 1', 'TOC 2', 'TOC 3')) {
        $tocStyle = $document.Styles.Item($tocStyleName)
        $tocStyle.Font.Name = 'Times New Roman'
        $tocStyle.Font.Size = 11
        $tocStyle.Font.Color = 0
        $tocStyle.ParagraphFormat.LineSpacingRule = 0
        $tocStyle.ParagraphFormat.SpaceAfter = 2
    }

    foreach ($reportTable in $document.Tables) {
        $reportTable.Range.Font.Name = 'Times New Roman'
        $reportTable.Range.Font.Size = 10.5
        $reportTable.Rows.AllowBreakAcrossPages = 0
    }

    # Create live contents fields after every heading and caption is in place.
    Replace-MarkerWithContents $document '[[TOC]]' $true
    Replace-MarkerWithContents $document '[[LOF]]' $false 'Caption,1'

    foreach ($contents in $document.TablesOfContents) {
        $contents.Update()
    }
    $document.Fields.Update() | Out-Null
    foreach ($contents in $document.TablesOfContents) {
        $contents.UpdatePageNumbers()
    }

    # Use discreet headers, page numbers and document metadata.
    foreach ($section in $document.Sections) {
        $section.PageSetup.DifferentFirstPageHeaderFooter = -1
        $header = $section.Headers.Item(1).Range
        $header.Text = 'Internship Report | Kamwanga Rahiim'
        $header.Font.Name = 'Times New Roman'
        $header.Font.Size = 9
        $header.ParagraphFormat.Alignment = 2

        $footer = $section.Footers.Item(1).Range
        $footer.Text = ''
        $footer.ParagraphFormat.Alignment = 1
        [void]$footer.Fields.Add($footer, -1, 'PAGE', $true)
        $footer.Font.Name = 'Times New Roman'
        $footer.Font.Size = 9
    }

    try {
        $document.BuiltInDocumentProperties.Item('Title').Value = 'Internship Report on Duqact and the Location Register Platform'
        $document.BuiltInDocumentProperties.Item('Author').Value = 'Kamwanga Rahiim'
        $document.BuiltInDocumentProperties.Item('Subject').Value = 'Software Engineering Internship at Satesoft'
        $document.BuiltInDocumentProperties.Item('Keywords').Value = 'Duqact, Location Register, Uganda, API, Satesoft, internship'
    }
    catch {
        Write-Warning 'Document metadata could not be updated.'
    }

    $document.Repaginate()
    foreach ($contents in $document.TablesOfContents) {
        $contents.Update()
        $contents.UpdatePageNumbers()
    }
    $document.Save()
    $document.ExportAsFixedFormat($OutputPdf, 17)
    $document.Close($false)
}
finally {
    if ($document) {
        try { $document.Close($false) } catch {}
    }
    $word.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}

Write-Output "Final report: $OutputDocx"
Write-Output "PDF export: $OutputPdf"
