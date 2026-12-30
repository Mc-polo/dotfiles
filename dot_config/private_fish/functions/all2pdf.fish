function to_a4_pdf --description "Yhdistää annetut tiedostot yhdeksi A4-kokoiseksi PDF-tiedostoksi"
    if test (count $argv) -lt 1
        echo "Käyttö: to_a4_pdf [-o ulostulo.pdf] tiedosto1 [tiedosto2 ...]"
        return 1
    end

    # Parsitaan valinnainen -o / --output -vipu
    argparse 'o/output=' -- $argv
    or return 1

    if test (count $argv) -lt 1
        echo "Virhe: Anna vähintään yksi lähdetiedosto."
        return 1
    end

    set -l out_pdf "yhdistetty_a4.pdf"
    if set -q _flag_output
        set out_pdf $_flag_output
    else if test (count $argv) -eq 1
        set out_pdf (path change-extension '.pdf' $argv[1])
        # Estetään lähdetiedoston ylikirjoitus, jos syöte on jo .pdf
        if test "$out_pdf" = "$argv[1]"
            set out_pdf (path change-extension '_a4.pdf' $argv[1])
        end
    end

    set -l tmp_dir (mktemp -d)
    set -l pdf_parts
    set -l idx 1

    for file in $argv
        if not test -f "$file"
            echo "Ohitetaan (tiedostoa ei löydy): $file" >&2
            continue
        end

        set -l ext (string lower (path extension "$file"))
        set -l part_pdf (printf "%s/%04d.pdf" $tmp_dir $idx)

        switch $ext
            case '.jpg' '.jpeg' '.png' '.webp' '.tif' '.tiff' '.bmp'
                # Kuvista suoraan A4-sivu (sovittaa kuvan sivulle ilman uudelleenpakkausta)
                img2pdf --pagesize A4 --auto-orient "$file" -o "$part_pdf"

            case '.md' '.markdown' '.txt' '.rst'
                # Teksti ja Markdown -> A4 PDF WeasyPrintillä (UTF-8 tuki ääkkösille)
                pandoc "$file" -o "$part_pdf" --pdf-engine=weasyprint \
                    -V papersize=a4 -V margin-top=20mm -V margin-bottom=20mm \
                    -V margin-left=20mm -V margin-right=20mm

            case '.html' '.htm'
                weasyprint "$file" "$part_pdf"

            case '.doc' '.docx' '.odt' '.rtf' '.xls' '.xlsx' '.ods'
                # Toimistoasiakirjat LibreOfficella PDF:ksi
                set -l lo_dir "$tmp_dir/lo_$idx"
                mkdir -p "$lo_dir"
                libreoffice --headless --convert-to pdf --outdir "$lo_dir" "$file" >/dev/null
                set -l generated (ls "$lo_dir"/*.pdf 2>/dev/null)
                if test -n "$generated"
                    mv "$generated[1]" "$part_pdf"
                end

            case '.pdf'
                # Skaalataan olemassa oleva PDF tarvittaessa A4-kokoon
                pdfjam --paper a4paper --outfile "$part_pdf" "$file" >/dev/null 2>&1
                or cp "$file" "$part_pdf"

            case '*'
                # Tuntemattomat tekstipohjaiset tiedostot (esim. koodi, lokit)
                if file -b --mime "$file" | string match -q 'text/*'
                    pandoc "$file" -o "$part_pdf" --pdf-engine=weasyprint -V papersize=a4
                else
                    echo "Ei tuettu tiedostomuoto: $file" >&2
                    continue
                end
        end

        if test -f "$part_pdf"
            set -a pdf_parts "$part_pdf"
            set idx (math $idx + 1)
        end
    end

    if test (count $pdf_parts) -eq 0
        echo "Virhe: Yhtään sivua ei saatu muunnettua." >&2
        rm -rf "$tmp_dir"
        return 1
    end

    # Yhdistetään kaikki väliaikaiset A4-PDF:t lopulliseksi tiedostoksi
    pdfunite $pdf_parts "$out_pdf"
    set -l status_code $status

    rm -rf "$tmp_dir"

    if test $status_code -eq 0
        echo "Luotu: $out_pdf"
    else
        echo "Virhe PDF-tiedostojen yhdistämisessä." >&2
        return 1
    end
end
