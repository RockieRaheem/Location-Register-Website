param(
    [Parameter(Mandatory = $true)]
    [string]$DocumentPath,

    [Parameter(Mandatory = $true)]
    [string]$PdfPath
)

$ErrorActionPreference = 'Stop'

function Get-CleanText {
    param($Paragraph)

    return ((($Paragraph.Range.Text -replace "`r", '') -replace ([string][char]7), '')).Trim()
}

function Set-ParagraphStyle {
    param($Document, [string]$Text, [string]$Style)

    if ($script:paragraphIndex -and $script:paragraphIndex.ContainsKey($Text)) {
        $script:paragraphIndex[$Text].Range.Style = $Document.Styles.Item($Style)
        return
    }

    foreach ($paragraph in $Document.Paragraphs) {
        if ((Get-CleanText $paragraph) -ceq $Text) {
            $paragraph.Range.Style = $Document.Styles.Item($Style)
            return
        }
    }

    throw "Paragraph not found: $Text"
}

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0

try {
    $document = $word.Documents.Open($DocumentPath)

    # Split the final original caption from the new appendix heading.
    foreach ($paragraph in $document.Paragraphs) {
        $text = Get-CleanText $paragraph
        if (
            $text.StartsWith('Figure A2:') -and
            $text.Contains('Appendix III:') -and
            -not ([string]$paragraph.Range.Style.NameLocal).StartsWith('TOC')
        ) {
            $offset = $text.IndexOf('Appendix III:', [StringComparison]::Ordinal)
            $splitPosition = $paragraph.Range.Start + $offset
            $breakRange = $document.Range($splitPosition, $splitPosition)
            $breakRange.Text = "`r"
            break
        }
    }

    # Index body paragraphs once. Repeated COM scans are prohibitively slow in Word.
    $script:paragraphIndex = @{}
    foreach ($paragraph in $document.Paragraphs) {
        $text = Get-CleanText $paragraph
        $styleName = [string]$paragraph.Range.Style.NameLocal
        if ($text -and -not $styleName.StartsWith('TOC') -and -not $script:paragraphIndex.ContainsKey($text)) {
            $script:paragraphIndex[$text] = $paragraph
        }
    }

    $heading1Texts = @(
        'DECLARATION',
        'APPROVAL BY THE FIELD SUPERVISOR',
        'APPROVAL BY THE UNIVERSITY SUPERVISOR',
        'DEDICATION',
        'ACKNOWLEDGEMENT',
        'EXECUTIVE SUMMARY',
        'TABLE OF CONTENTS',
        'LIST OF FIGURES',
        'LIST OF ABBREVIATIONS AND ACRONYMS',
        'CHAPTER ONE: BACKGROUND TO THE INTERNSHIP EXERCISE',
        'CHAPTER TWO: INTERNSHIP ACTIVITIES, EXPERIENCES, LESSONS AND SKILLS ACQUIRED',
        'CHAPTER THREE: CHALLENGES TO THE INTERNSHIP EXERCISE',
        'CHAPTER FOUR: CONCLUSIONS AND RECOMMENDATIONS',
        'REFERENCES',
        'APPENDICES'
    )
    foreach ($text in $heading1Texts) {
        Set-ParagraphStyle $document $text 'Heading 1'
    }

    $heading2Texts = @(
        '1.0 Background to the Internship Exercise',
        '1.1 Background of Satesoft',
        '1.2 Organisational Setting and Scope of the Internship',
        '1.3 Intern-Supervisor and Team Relationship',
        '2.0 Introduction',
        '2.1 Internship Activities',
        '2.2 Initial Code Review of Duqact',
        '2.3 Addressing Findings and Improving Duqact',
        '2.4 Development of the Location Register Platform',
        '2.5 Business Exposure Through Duqact Organisational Visits',
        '2.6 Duqact User Interface Evidence',
        '2.7 Internship Experiences',
        '2.8 Lessons Learned and Skills Acquired',
        '3.0 Introduction',
        '3.1 University-Related Challenges',
        '3.2 Work Placement and Technical Challenges',
        '3.3 Personal Challenges',
        '3.4 How the Challenges Were Managed',
        '4.0 Introduction',
        '4.1 Conclusion',
        '4.2 Recommendations',
        'Appendix I: Initial Code Review Summary',
        'Appendix II: Supporting Duqact Screenshots',
        'Appendix III: Location Register Technical Evidence',
        'Appendix IV: Evidence and Confidentiality Note'
    )
    foreach ($text in $heading2Texts) {
        Set-ParagraphStyle $document $text 'Heading 2'
    }

    foreach ($appendixHeading in @(
        'Appendix I: Initial Code Review Summary',
        'Appendix II: Supporting Duqact Screenshots',
        'Appendix III: Location Register Technical Evidence',
        'Appendix IV: Evidence and Confidentiality Note'
    )) {
        $script:paragraphIndex[$appendixHeading].Range.ParagraphFormat.PageBreakBefore = -1
    }

    $heading3Texts = @(
        '1.0.1 Objectives of the internship',
        '1.0.2 Benefits of the internship',
        '1.1.1 Duqact and the problem it addresses',
        '1.1.2 The Location Register Platform',
        '1.1.3 Software Engineering Context',
        '2.1.1 Position and role in the organisation',
        '2.1.2 Duties and responsibilities',
        '2.1.3 Main stages of the work',
        '2.2.1 Loader and checkbox components',
        '2.2.2 Circular progress and component state',
        '2.2.3 Record deletion and error handling',
        '2.2.4 Dropdowns and reusable forms',
        '2.3.1 Improving component reliability',
        '2.3.2 Improving the user experience',
        '2.3.3 Improving maintainability',
        '2.3.4 Working toward a more stable release',
        '2.3.5 Working with another software engineer',
        '2.4.1 Problem Definition and Requirements',
        '2.4.2 Country-Specific Hierarchies and Reference Identifiers',
        '2.4.3 Data Sources, Reconciliation and Provenance',
        '2.4.4 Database and Application Architecture',
        '2.4.5 Map Visualisation and Shop Location Context',
        '2.4.6 API Access and Geographic Scoping',
        '2.4.7 Roles, Contributions, Leadership and Accountability',
        '2.4.8 Validation, Security and Testing',
        '2.4.9 Current Status and Limitations',
        '2.8.1 Technical Skills',
        '2.8.2 Professional and Personal Skills',
        '2.8.3 Business Communication and Product Understanding',
        '3.2.1 Administrative Data and Hierarchy Challenges',
        '3.2.2 API Access and Security Challenges',
        '3.2.3 Product Presentation Challenges',
        '4.2.1 Recommendations to Satesoft',
        '4.2.2 Recommendations to the University',
        '4.2.3 Recommendations to the School of Computing and Engineering',
        '4.2.4 Recommendations to Fellow Students'
    )
    foreach ($text in $heading3Texts) {
        Set-ParagraphStyle $document $text 'Heading 3'
    }

    $captionTexts = @(
        'Figure 1: Duqact dashboard showing transaction and sales summaries.',
        'Figure 2: Sales Desk used to select products and enter sales.',
        'Figure 3: Credit-related payment screen with customer and amount fields.',
        'Figure 4: Stock-level report showing product quantities and stock movement.',
        'Figure 5: Product sales report used to review stock and sales performance.',
        'Figure 6: User summary report showing transactions associated with different staff members.',
        'Figure 7: Shop expense records in Duqact.',
        'Figure 8: Africa-wide Location Register analytics dashboard used for country exploration. Screenshot captured during report preparation.',
        'Figure 9: Uganda administrative map showing district and city boundaries and an active-shop marker. Screenshot captured during report preparation.',
        'Figure 10: Service-client administration showing geographic boundaries, permission scopes, usage limits and revocation. Credential values are masked.',
        'Figure A1: Payment screen displaying receipt and balance fields.',
        'Figure A2: Payment screen showing a different received amount and resulting balance.',
        'Figure A3: Location registry SQL migration defining country-specific hierarchy levels.',
        'Figure A4: Automated validation of scoped API service credentials.'
    )
    foreach ($text in $captionTexts) {
        Set-ParagraphStyle $document $text 'Caption'
    }

    # The abbreviation table must be body text, not a series of chapter headings.
    foreach ($table in $document.Tables) {
        $firstCell = Get-CleanText $table.Cell(1, 1).Range.Paragraphs.Item(1)
        if ($firstCell -eq 'Term') {
            $table.Range.Style = $document.Styles.Item('Normal')
            $table.Range.Font.Name = 'Times New Roman'
            $table.Range.Font.Size = 10.5
            $table.Rows.Item(1).Range.Bold = -1
        }
    }

    if ($document.TablesOfContents.Count -ge 2) {
        $figureField = $document.TablesOfContents.Item(2).Range.Fields.Item(1)
        $figureField.Code.Text = ' TOC \h \z \t Caption,1 '
    }

    foreach ($contents in $document.TablesOfContents) {
        $contents.Update()
    }
    $document.Fields.Update() | Out-Null
    $document.Repaginate()
    foreach ($contents in $document.TablesOfContents) {
        $contents.Update()
        $contents.UpdatePageNumbers()
    }

    $document.Save()
    $document.ExportAsFixedFormat($PdfPath, 17)
    $document.Close($false)
}
finally {
    if ($document) {
        try { $document.Close($false) } catch {}
    }
    $word.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}

Write-Output "Repaired report: $DocumentPath"
Write-Output "Updated PDF: $PdfPath"
