from io import BytesIO
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle


def generate_assessment_pdf(
    session_code: str,
    created_at: datetime,
    clinician_name: str,
    patient_code: str,
    patient_name: str,
    patient_age: int,
    patient_sex: str,
    ai_data: Optional[Dict[str, Any]],
    verdict_data: Optional[Dict[str, Any]],
) -> bytes:
    """Builds a clinical screening PDF report from decrypted assessment data."""
    buffer = BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        rightMargin=18 * mm,
        leftMargin=18 * mm,
        topMargin=18 * mm,
        bottomMargin=18 * mm,
        title=f"GLANCE Screening Report - {session_code}",
    )

    styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "GlanceTitle",
        parent=styles["Heading1"],
        fontSize=18,
        textColor=colors.HexColor("#0F4C81"),
        spaceAfter=4,
    )
    subtitle_style = ParagraphStyle(
        "GlanceSub",
        parent=styles["Normal"],
        fontSize=9.5,
        textColor=colors.HexColor("#555555"),
        spaceAfter=14,
    )
    section_style = ParagraphStyle(
        "GlanceSection",
        parent=styles["Heading2"],
        fontSize=12,
        textColor=colors.HexColor("#0F4C81"),
        spaceBefore=10,
        spaceAfter=6,
    )
    body_style = ParagraphStyle(
        "GlanceBody",
        parent=styles["Normal"],
        fontSize=10,
        leading=14,
    )
    disclaimer_style = ParagraphStyle(
        "GlanceDisclaimer",
        parent=styles["Normal"],
        fontSize=8.5,
        leading=12,
        textColor=colors.HexColor("#666666"),
    )

    story: List[Any] = []

    # Header
    story.append(Paragraph("GLANCE — Non-Invasive Clinical Screening Report", title_style))
    generated_ts = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    story.append(
        Paragraph(
            f"Session ID: <b>{session_code}</b> &nbsp;|&nbsp; Generated: {generated_ts}",
            subtitle_style,
        )
    )

    # Patient & Clinician Metadata Table
    story.append(Paragraph("1. Patient & Session Information", section_style))
    meta_rows = [
        ["Patient Name", patient_name, "Patient Code", patient_code],
        ["Age / Sex", f"{patient_age} yrs / {patient_sex}", "Evaluator", clinician_name],
        ["Assessment Date", created_at.strftime("%Y-%m-%d %H:%M UTC"), "Encryption", "AES-256 at Rest"],
    ]
    meta_table = Table(meta_rows, colWidths=[34 * mm, 53 * mm, 34 * mm, 53 * mm])
    meta_table.setStyle(
        TableStyle([
            ("BACKGROUND", (0, 0), (0, -1), colors.HexColor("#F0F4F8")),
            ("BACKGROUND", (2, 0), (2, -1), colors.HexColor("#F0F4F8")),
            ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
            ("FONTNAME", (2, 0), (2, -1), "Helvetica-Bold"),
            ("FONTSIZE", (0, 0), (-1, -1), 9.5),
            ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
            ("PADDING", (0, 0), (-1, -1), 6),
        ])
    )
    story.append(meta_table)
    story.append(Spacer(1, 8))

    # AI Screening Summary
    story.append(Paragraph("2. Multimodal ViT AI Screening Summary", section_style))
    if ai_data:
        referral_text = "YES — Specialist Referral Recommended" if ai_data["needs_referral"] else "No Immediate Referral Flagged"
        summary_rows = [
            ["Overall Risk Level", str(ai_data["risk_level"]).upper()],
            ["Model Uncertainty", f"{ai_data['uncertainty']:.4f}"],
            ["Referral Recommendation", referral_text],
            ["Model Version", str(ai_data["model_version"])],
        ]
        summary_table = Table(summary_rows, colWidths=[55 * mm, 119 * mm])
        summary_table.setStyle(
            TableStyle([
                ("BACKGROUND", (0, 0), (0, -1), colors.HexColor("#F0F4F8")),
                ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                ("FONTNAME", (1, 0), (1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 9.5),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
                ("PADDING", (0, 0), (-1, -1), 6),
            ])
        )
        story.append(summary_table)
        story.append(Spacer(1, 8))

        # Condition Predictions Table
        if ai_data.get("predictions"):
            story.append(Paragraph("3. Condition-Level Risk & Confidence Breakdown", section_style))
            pred_rows = [["Condition Code", "Risk Score", "Model Confidence"]]
            for pred in ai_data["predictions"]:
                pred_rows.append([
                    str(pred["condition_code"]),
                    f"{pred['risk_score'] * 100:.1f}%",
                    f"{pred['confidence'] * 100:.1f}%",
                ])
            pred_table = Table(pred_rows, colWidths=[74 * mm, 50 * mm, 50 * mm])
            pred_table.setStyle(
                TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#0F4C81")),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 9.5),
                    ("ALIGN", (1, 1), (-1, -1), "CENTER"),
                    ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
                    ("PADDING", (0, 0), (-1, -1), 6),
                ])
            )
            story.append(pred_table)
            story.append(Spacer(1, 8))

        # Anatomical Surface Contributions
        if ai_data.get("surfaces"):
            story.append(Paragraph("4. Anatomical Surface Attention Contributions", section_style))
            surf_rows = [["Anatomical Surface", "Attention Weight / Contribution"]]
            for s in ai_data["surfaces"]:
                contrib = f"{s['surface_contribution'] * 100:.1f}%" if s["surface_contribution"] is not None else "N/A"
                surf_rows.append([str(s["surface_type"]).replace("_", " ").title(), contrib])
            surf_table = Table(surf_rows, colWidths=[94 * mm, 80 * mm])
            surf_table.setStyle(
                TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#0F4C81")),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                    ("FONTSIZE", (0, 0), (-1, -1), 9.5),
                    ("ALIGN", (1, 1), (-1, -1), "CENTER"),
                    ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
                    ("PADDING", (0, 0), (-1, -1), 6),
                ])
            )
            story.append(surf_table)
            story.append(Spacer(1, 8))
    else:
        story.append(Paragraph("AI screening analysis has not completed for this session yet.", body_style))
        story.append(Spacer(1, 8))

    # Clinician Verdict
    story.append(Paragraph("5. Clinician Evaluation & Final Verdict", section_style))
    if verdict_data:
        verdict_rows = [
            ["Clinician Decision", str(verdict_data["verdict_status"])],
            ["Decided At", verdict_data["decided_at"].strftime("%Y-%m-%d %H:%M UTC")],
            ["Clinical Notes", verdict_data.get("comment") or "No additional comments provided."],
        ]
        verdict_table = Table(verdict_rows, colWidths=[45 * mm, 129 * mm])
        verdict_table.setStyle(
            TableStyle([
                ("BACKGROUND", (0, 0), (0, -1), colors.HexColor("#F0F4F8")),
                ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 9.5),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
                ("PADDING", (0, 0), (-1, -1), 6),
            ])
        )
        story.append(verdict_table)
    else:
        story.append(Paragraph("Pending clinician review and verdict.", body_style))

    story.append(Spacer(1, 14))
    story.append(
        Paragraph(
            "<b>Clinical Disclaimer:</b> This report is generated by the GLANCE AI Decision-Support System "
            "for non-invasive screening assistance only and does not constitute a definitive medical diagnosis. "
            "Final clinical decisions remain the responsibility of a qualified healthcare professional.",
            disclaimer_style,
        )
    )

    doc.build(story)
    return buffer.getvalue()
