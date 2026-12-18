%% ============================================================
% FINAL ANALYSIS PIPELINE (FULL, ORDER-CORRECT, WT + WT vs KO)
% Purkinje Cell Ca2+ vs CR% and CR_amplitude
% ============================================================

clear; clc; close all;

%% ============================================================
% 1) Select and load Excel file
% ============================================================

[file, path] = uigetfile('*.xlsx','Select PC Ca2+ Excel file');
if isequal(file,0)
    error('No file selected. Script stopped.');
end
fname = fullfile(path, file);

T = readtable(fname,'VariableNamingRule','preserve');

%% ============================================================
% 2) CLEAN & STANDARDIZE COLUMN NAMES (ROBUST)
% ============================================================

origNames = T.Properties.VariableNames;
newNames  = origNames;

for i = 1:numel(origNames)
    lname = lower(origNames{i});

    if contains(lname,'cr') && contains(lname,'%')
        newNames{i} = 'CR_percent';

    elseif contains(lname,'cr') && contains(lname,'amp')
        newNames{i} = 'CR_amplitude';

    elseif contains(lname,'peak1')
        newNames{i} = 'Peak1_z_CS';

    elseif contains(lname,'peak2')
        newNames{i} = 'Peak2_z_US';

    elseif strcmpi(origNames{i},'animalid')
        newNames{i} = 'AnimalID';

    elseif strcmpi(origNames{i},'phase')
        newNames{i} = 'Phase';

    elseif strcmpi(origNames{i},'genotype')
        newNames{i} = 'Genotype';
    end
end

%% ===== PATCH 0: make renaming safe (prevents duplicates & missing Genotype) =====
% If two columns both match "amp" or "%", the loop can assign the same new name twice.
% This patch keeps the first match and leaves the others unchanged.

used = containers.Map();  % track names already used
for i = 1:numel(newNames)
    nm = newNames{i};
    if isKey(used, nm)
        % revert to original name to avoid duplicates
        newNames{i} = origNames{i};
    else
        used(nm) = true;
    end
end



T.Properties.VariableNames = newNames;

requiredVars = {'AnimalID','Phase','CR_percent','CR_amplitude', ...
                'Peak1_z_CS','Peak2_z_US','Genotype'};
assert(all(ismember(requiredVars, T.Properties.VariableNames)), ...
    'ERROR: Required columns missing after renaming');

%% ============================================================
% 3) Enforce correct variable types
% ============================================================

T.AnimalID = categorical(T.AnimalID);
T.Phase    = categorical(T.Phase, {'Acq','Ext','Reacq'});
T.Genotype = categorical(T.Genotype, {'WT','KO'});

%% ============================================================
% MAIN RESULTS — LINEAR MIXED EFFECTS MODELS (ORIGINAL, KEPT)
% ============================================================

fprintf('\n=== LME using CR_percent ===\n');

lme_CS_pct = fitlme(T, ...
    'Peak1_z_CS ~ CR_percent * Phase + (CR_percent | AnimalID)');
disp(anova(lme_CS_pct));

lme_US_pct = fitlme(T, ...
    'Peak2_z_US ~ CR_percent * Phase + (CR_percent | AnimalID)');
disp(anova(lme_US_pct));

fprintf('\n=== LME using CR_amplitude ===\n');

lme_CS_amp = fitlme(T, ...
    'Peak1_z_CS ~ CR_amplitude * Phase + (CR_amplitude | AnimalID)');
disp(anova(lme_CS_amp));

lme_US_amp = fitlme(T, ...
    'Peak2_z_US ~ CR_amplitude * Phase + (CR_amplitude | AnimalID)');
disp(anova(lme_US_amp));

fprintf('\n=== LME using CR_percent + CR_amplitude ===\n');

lme_CS_both = fitlme(T, ...
    'Peak1_z_CS ~ CR_percent + CR_amplitude + Phase + (1 | AnimalID)');
disp(anova(lme_CS_both));

lme_US_both = fitlme(T, ...
    'Peak2_z_US ~ CR_percent + CR_amplitude + Phase + (1 | AnimalID)');
disp(anova(lme_US_both));


%% ============================================================
% WT vs KO — LME with Genotype (NEW ANALYSIS, DOES NOT REMOVE OLD)
% ============================================================

fprintf('\n=== WT vs KO: LME with Genotype (CR_percent) ===\n');

% Full interaction: slope differences by Phase AND Genotype
lme_CS_pct_G = fitlme(T, ...
    'Peak1_z_CS ~ CR_percent * Phase * Genotype + (CR_percent | AnimalID)');
disp('CS-aligned: Peak1_z_CS ~ CR% * Phase * Genotype');
disp(anova(lme_CS_pct_G));
disp(lme_CS_pct_G.Coefficients);

lme_US_pct_G = fitlme(T, ...
    'Peak2_z_US ~ CR_percent * Phase * Genotype + (CR_percent | AnimalID)');
disp('US-aligned: Peak2_z_US ~ CR% * Phase * Genotype');
disp(anova(lme_US_pct_G));
disp(lme_US_pct_G.Coefficients);


fprintf('\n=== WT vs KO: LME with Genotype (CR_amplitude) ===\n');

lme_CS_amp_G = fitlme(T, ...
    'Peak1_z_CS ~ CR_amplitude * Phase * Genotype + (CR_amplitude | AnimalID)');
disp('CS-aligned: Peak1_z_CS ~ Amp * Phase * Genotype');
disp(anova(lme_CS_amp_G));
disp(lme_CS_amp_G.Coefficients);

lme_US_amp_G = fitlme(T, ...
    'Peak2_z_US ~ CR_amplitude * Phase * Genotype + (CR_amplitude | AnimalID)');
disp('US-aligned: Peak2_z_US ~ Amp * Phase * Genotype');
disp(anova(lme_US_amp_G));
disp(lme_US_amp_G.Coefficients);


%% ============================================================
% PHASE-WISE WT vs KO (WITHIN-PHASE GENOTYPE EFFECTS)
% This answers: within Acq / Ext / Reacq, is WT different from KO?
% (adjusting for CR_percent or CR_amplitude; random effects by AnimalID)
%% ============================================================

fprintf('\n=== Phase-wise WT vs KO (separate LMEs within each Phase) ===\n');

phasesPW = categories(T.Phase);

for p = 1:numel(phasesPW)
    ph = phasesPW{p};
    Tph = T(T.Phase == ph, :);

    fprintf('\n--- Phase: %s ---\n', ph);

    % -------------------------
    % CS-aligned Ca2+ ~ CR_percent + Genotype
    % -------------------------
    try
        lme_CS_pw_pct = fitlme(Tph, ...
            'Peak1_z_CS ~ CR_percent + Genotype + (CR_percent | AnimalID)');
        fprintf('CS-aligned: Peak1_z_CS ~ CR_percent + Genotype\n');
        disp(anova(lme_CS_pw_pct));
        disp(lme_CS_pw_pct.Coefficients);
    catch ME
        fprintf('CS-aligned (CR%%): model failed (%s)\n', ME.message);
    end

    % -------------------------
    % US-aligned Ca2+ ~ CR_percent + Genotype
    % -------------------------
    try
        lme_US_pw_pct = fitlme(Tph, ...
            'Peak2_z_US ~ CR_percent + Genotype + (CR_percent | AnimalID)');
        fprintf('US-aligned: Peak2_z_US ~ CR_percent + Genotype\n');
        disp(anova(lme_US_pw_pct));
        disp(lme_US_pw_pct.Coefficients);
    catch ME
        fprintf('US-aligned (CR%%): model failed (%s)\n', ME.message);
    end

    % -------------------------
    % CS-aligned Ca2+ ~ CR_amplitude + Genotype
    % -------------------------
    try
        lme_CS_pw_amp = fitlme(Tph, ...
            'Peak1_z_CS ~ CR_amplitude + Genotype + (CR_amplitude | AnimalID)');
        fprintf('CS-aligned: Peak1_z_CS ~ CR_amplitude + Genotype\n');
        disp(anova(lme_CS_pw_amp));
        disp(lme_CS_pw_amp.Coefficients);
    catch ME
        fprintf('CS-aligned (Amp): model failed (%s)\n', ME.message);
    end

    % -------------------------
    % US-aligned Ca2+ ~ CR_amplitude + Genotype
    % -------------------------
    try
        lme_US_pw_amp = fitlme(Tph, ...
            'Peak2_z_US ~ CR_amplitude + Genotype + (CR_amplitude | AnimalID)');
        fprintf('US-aligned: Peak2_z_US ~ CR_amplitude + Genotype\n');
        disp(anova(lme_US_pw_amp));
        disp(lme_US_pw_amp.Coefficients);
    catch ME
        fprintf('US-aligned (Amp): model failed (%s)\n', ME.message);
    end
end

fprintf('\nNOTE: In each phase-wise model, the WT vs KO difference is the p-value of Genotype_KO.\n');


%% ============================================================
% PHASE-SPECIFIC WT vs KO COMPARISONS (POST-HOC CONTRASTS)
% Uses coefTest on already-fitted Genotype LMEs
%% ============================================================

fprintf('\n=== Phase-specific WT vs KO contrasts (LME) ===\n');

models = { ...
    lme_CS_pct_G, 'CS-aligned Ca2+ ~ CR%'; ...
    lme_US_pct_G, 'US-aligned Ca2+ ~ CR%'; ...
    lme_CS_amp_G, 'CS-aligned Ca2+ ~ Amp'; ...
    lme_US_amp_G, 'US-aligned Ca2+ ~ Amp'};

for i = 1:size(models,1)
    mdl   = models{i,1};
    label = models{i,2};

    fprintf('\n--- %s ---\n', label);

    % Acquisition (baseline phase)
    try
        p_acq = coefTest(mdl, 'Genotype_KO = 0');
        fprintf('Acquisition: WT vs KO p = %.4g\n', p_acq);
    catch
        fprintf('Acquisition: contrast not estimable\n');
    end

    % Extinction
    try
        p_ext = coefTest(mdl, ...
            'Genotype_KO + Phase_Ext:Genotype_KO = 0');
        fprintf('Extinction:  WT vs KO p = %.4g\n', p_ext);
    catch
        fprintf('Extinction:  contrast not estimable\n');
    end

    % Reacquisition
    try
        p_reacq = coefTest(mdl, ...
            'Genotype_KO + Phase_Reacq:Genotype_KO = 0');
        fprintf('Reacquisition: WT vs KO p = %.4g\n', p_reacq);
    catch
        fprintf('Reacquisition: contrast not estimable\n');
    end
end


fprintf('\nNOTE: key WT vs KO slope term is CR_percent:Genotype or CR_amplitude:Genotype.\n');
fprintf('Phase-specific WT vs KO slope differences are CR_percent:Phase:Genotype (or Amp:Phase:Genotype).\n');

%% ============================================================
% MAIN SUMMARY FIGURE — CS Ca2+ vs CR% (PHASE-INDEPENDENT)
% Matches LME: CR% significant, Phase & Phase×CR% not significant
% ============================================================

figure('Color','w'); hold on; grid off;

% Color points by phase (descriptive only)
gscatter(T.CR_percent, T.Peak1_z_CS, T.Phase, ...
    [0.3 0.6 0.9; 0.3 0.8 0.4; 0.9 0.4 0.4], '.', 18);

% Single pooled regression line
p = polyfit(T.CR_percent, T.Peak1_z_CS, 1);
xx = linspace(min(T.CR_percent), max(T.CR_percent), 200);
plot(xx, polyval(p,xx), 'k-', 'LineWidth', 2);

xlabel('CR%');
ylabel('CS-aligned Ca^{2+}');
title('CS Ca^{2+} scales with CR% independent of phase');

% Annotate stats (from LME)
text(0.02, 0.98, ...
    sprintf(['CR%% main effect: p = 0.010\n', ...
             'Phase: n.s.\n', ...
             'Phase × CR%%: n.s.']), ...
    'Units','normalized', ...
    'VerticalAlignment','top', ...
    'FontSize',11);

legend({'Acq','Ext','Reacq','Pooled fit'}, 'Location','best');

%% ============================================================
% SCATTER + REGRESSION (SESSION-LEVEL, VISUAL ONLY)
% ============================================================

phasesT = categories(T.Phase);

figure('Color','w'); tiledlayout(1,3);
for p = 1:3
    nexttile; hold on; grid off;
    sel = T.Phase == phasesT{p};
    scatterWithReg(T.CR_percent(sel), T.Peak1_z_CS(sel));
    xlabel('CR%'); ylabel('CS-aligned Ca^{2+}');
    title(phasesT{p});
end

%% ============================================================
% SCATTER + REGRESSION (CS-aligned Ca2+, WT vs KO, VISUAL)
% ============================================================

figure('Color','w'); tiledlayout(1,3);
phasesT = categories(T.Phase);

for p = 1:3
    nexttile; hold on; grid off;

    % -------------------------
    % WT
    % -------------------------
    selWT = T.Phase==phasesT{p} & T.Genotype=='WT';
    scatter(T.CR_percent(selWT), T.Peak1_z_CS(selWT), ...
            25, 'b', 'filled', 'MarkerFaceAlpha',0.5);
    scatterWithReg(T.CR_percent(selWT), T.Peak1_z_CS(selWT));

    % -------------------------
    % KO
    % -------------------------
    selKO = T.Phase==phasesT{p} & T.Genotype=='KO';
    scatter(T.CR_percent(selKO), T.Peak1_z_CS(selKO), ...
            25, 'r', 'filled', 'MarkerFaceAlpha',0.5);
    scatterWithReg(T.CR_percent(selKO), T.Peak1_z_CS(selKO));

    % -------------------------
    % Spearman rho (session-level, descriptive)
    % -------------------------
    if sum(selWT) >= 3
        rhoWT = corr(T.CR_percent(selWT), T.Peak1_z_CS(selWT), ...
                     'Type','Spearman','Rows','complete');
    else
        rhoWT = NaN;
    end

    if sum(selKO) >= 3
        rhoKO = corr(T.CR_percent(selKO), T.Peak1_z_CS(selKO), ...
                     'Type','Spearman','Rows','complete');
    else
        rhoKO = NaN;
    end

    % -------------------------
    % Annotate rho values
    % -------------------------
    txt = sprintf('\\rho_{WT}=%.2f\n\\rho_{KO}=%.2f', rhoWT, rhoKO);
    text(0.05, 0.95, txt, 'Units','normalized', ...
         'VerticalAlignment','top', 'FontSize',11);

    xlabel('CR%');
    ylabel('CS-aligned Ca^{2+}');
    title(phasesT{p});

    if p==1
        legend({'WT','WT fit','KO','KO fit'}, 'Location','best');
    end
end

%% ============================================================
% SCATTER + REGRESSION (US-aligned Ca2+, WT vs KO, VISUAL)
% ============================================================

figure('Color','w'); tiledlayout(1,3);
phasesT = categories(T.Phase);

for p = 1:3
    nexttile; hold on; grid off;

    % -------------------------
    % WT
    % -------------------------
    selWT = T.Phase==phasesT{p} & T.Genotype=='WT';
    scatter(T.CR_percent(selWT), T.Peak2_z_US(selWT), ...
            25, 'b', 'filled', 'MarkerFaceAlpha',0.5);
    scatterWithReg(T.CR_percent(selWT), T.Peak2_z_US(selWT));

    % -------------------------
    % KO
    % -------------------------
    selKO = T.Phase==phasesT{p} & T.Genotype=='KO';
    scatter(T.CR_percent(selKO), T.Peak2_z_US(selKO), ...
            25, 'r', 'filled', 'MarkerFaceAlpha',0.5);
    scatterWithReg(T.CR_percent(selKO), T.Peak2_z_US(selKO));

    % -------------------------
    % Spearman rho (session-level)
    % -------------------------
    if sum(selWT) >= 3
        rhoWT = corr(T.CR_percent(selWT), T.Peak2_z_US(selWT), ...
                     'Type','Spearman','Rows','complete');
    else
        rhoWT = NaN;
    end

    if sum(selKO) >= 3
        rhoKO = corr(T.CR_percent(selKO), T.Peak2_z_US(selKO), ...
                     'Type','Spearman','Rows','complete');
    else
        rhoKO = NaN;
    end

    % -------------------------
    % Annotate rho values
    % -------------------------
    txt = sprintf('\\rho_{WT}=%.2f\n\\rho_{KO}=%.2f', rhoWT, rhoKO);
    text(0.05, 0.95, txt, 'Units','normalized', ...
         'VerticalAlignment','top', 'FontSize',11);

    xlabel('CR%');
    ylabel('US-aligned Ca^{2+}');
    title(phasesT{p});

    if p==1
        legend({'WT','WT fit','KO','KO fit'}, 'Location','best');
    end
end

%% ============================================================
% SUPPLEMENT — PER-ANIMAL SPEARMAN CORRELATIONS (ORIGINAL R)
% ============================================================

animals = categories(T.AnimalID);
phases  = categories(T.Phase);
rows = {};

for a = 1:numel(animals)
    for p = 1:numel(phases)
        sel = T.AnimalID==animals{a} & T.Phase==phases{p};
        if sum(sel) >= 3
            rows(end+1,:) = { ...
                animals{a}, phases{p}, ...
                corr(T.CR_percent(sel),T.Peak1_z_CS(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_percent(sel),T.Peak2_z_US(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_amplitude(sel),T.Peak1_z_CS(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_amplitude(sel),T.Peak2_z_US(sel),'Type','Spearman','Rows','complete')};
        end
    end
end

R = cell2table(rows, ...
    'VariableNames',{'AnimalID','Phase', ...
                     'Rho_CS_CRpercent','Rho_US_CRpercent', ...
                     'Rho_CS_CRamplitude','Rho_US_CRamplitude'});

R.AnimalID = categorical(R.AnimalID);
R.Phase    = categorical(R.Phase, {'Acq','Ext','Reacq'});
phasesR    = categories(R.Phase);


%% ============================================================
% PER-ANIMAL FIGURES — ORIGINAL (WT ONLY)
%% ============================================================


%% ============================================================
% ADDITIONAL: PER-ANIMAL SPEARMAN WITH GENOTYPE (R2)
% ============================================================

rows2 = {};

for a = 1:numel(animals)
    for p = 1:numel(phases)
        sel = T.AnimalID==animals{a} & T.Phase==phases{p};
        if sum(sel) >= 3
            geno = T.Genotype(find(sel,1));

            rows2(end+1,:) = { ...
                animals{a}, geno, phases{p}, ...
                corr(T.CR_percent(sel),T.Peak1_z_CS(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_percent(sel),T.Peak2_z_US(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_amplitude(sel),T.Peak1_z_CS(sel),'Type','Spearman','Rows','complete'), ...
                corr(T.CR_amplitude(sel),T.Peak2_z_US(sel),'Type','Spearman','Rows','complete')};
        end
    end
end

R2 = cell2table(rows2, ...
    'VariableNames',{'AnimalID','Genotype','Phase', ...
                     'Rho_CS_CRpercent','Rho_US_CRpercent', ...
                     'Rho_CS_CRamplitude','Rho_US_CRamplitude'});

R2.AnimalID = categorical(R2.AnimalID);
R2.Genotype = categorical(R2.Genotype, {'WT','KO'});
R2.Phase    = categorical(R2.Phase, {'Acq','Ext','Reacq'});
phasesR2   = categories(R2.Phase);


%% ============================================================
% WT vs KO stats on per-animal Spearman rho (NEW)
% Uses Wilcoxon rank-sum (nonparametric) by default
% ============================================================

fprintf('\n=== WT vs KO: per-animal Spearman rho comparisons (ranksum) ===\n');

metrics = { ...
    'Rho_CS_CRpercent', 'CS rho (CR% vs CS Ca2+)'; ...
    'Rho_US_CRpercent', 'US rho (CR% vs US Ca2+)'; ...
    'Rho_CS_CRamplitude', 'CS rho (Amp vs CS Ca2+)'; ...
    'Rho_US_CRamplitude', 'US rho (Amp vs US Ca2+)'};

for m = 1:size(metrics,1)
    varName = metrics{m,1};
    label   = metrics{m,2};

    fprintf('\n--- %s ---\n', label);

    for p = 1:numel(phasesR2)
        ph = phasesR2{p};
        selP = (R2.Phase == ph);

        wt = R2.(varName)(selP & R2.Genotype=='WT');
        ko = R2.(varName)(selP & R2.Genotype=='KO');

        % Need >=2 per group for a meaningful ranksum
        if numel(wt) >= 2 && numel(ko) >= 2
            p_rs = ranksum(wt, ko);   % two-sided by default
            fprintf('Phase %s: WT(n=%d) vs KO(n=%d) ranksum p = %.4g\n', ...
                ph, numel(wt), numel(ko), p_rs);
        else
            fprintf('Phase %s: not enough animals (WT n=%d, KO n=%d)\n', ...
                ph, numel(wt), numel(ko));
        end
    end
end


% PER-ANIMAL SPEARMAN — US Ca2+ vs CR% (WT + KO)
% ============================================================

figure('Color','w'); tiledlayout(1,3);

for p = 1:3
    nexttile; hold on; grid off;

    % -------------------------
    % WT animals
    % -------------------------
    selWT = R2.Phase==phasesR2{p} & R2.Genotype=='WT';
    xWT = ones(sum(selWT),1);          % x = 1
    scatter(xWT, R2.Rho_US_CRpercent(selWT), ...
            80, 'b', 'filled');

    % -------------------------
    % KO animals
    % -------------------------
    selKO = R2.Phase==phasesR2{p} & R2.Genotype=='KO';
    xKO = 2*ones(sum(selKO),1);         % x = 2
    scatter(xKO, R2.Rho_US_CRpercent(selKO), ...
            80, 'r', 'filled');

    % -------------------------
    % Formatting
    % -------------------------
    yline(0,'--');
    xlim([0.5 2.5]);
    xticks([1 2]);
    xticklabels({'WT','KO'});

    title(phasesR2{p});
    ylabel('Spearman \rho (CR% vs US Ca^{2+})');
end


%% ============================================================
% NEW FIGURES — WT vs KO (US Ca2+ vs CR%)
% ============================================================

figure('Color','w'); tiledlayout(1,3);
for p = 1:3
    nexttile; hold on; grid off;
    sel = R2.Phase == phasesR2{p};
    boxchart(R2.Genotype(sel), R2.Rho_US_CRpercent(sel));
    yline(0,'--');
    title(phasesR2{p});
    ylabel('Spearman \rho (CR% vs US Ca^{2+})');
end

%% ============================================================
% NEW FIGURES — WT vs KO (CS Ca2+ vs CR%)
% ============================================================

figure('Color','w'); tiledlayout(1,3);

for p = 1:3
    nexttile; hold on; grid off;

    % -------------------------
    % WT animals
    % -------------------------
    selWT = R2.Phase==phasesR2{p} & R2.Genotype=='WT';
    xWT = ones(sum(selWT),1);
    scatter(xWT, R2.Rho_CS_CRpercent(selWT), ...
            80, 'b', 'filled');

    % -------------------------
    % KO animals
    % -------------------------
    selKO = R2.Phase==phasesR2{p} & R2.Genotype=='KO';
    xKO = 2*ones(sum(selKO),1);
    scatter(xKO, R2.Rho_CS_CRpercent(selKO), ...
            80, 'r', 'filled');

    % -------------------------
    % Formatting
    % -------------------------
    yline(0,'--');
    xlim([0.5 2.5]);
    xticks([1 2]);
    xticklabels({'WT','KO'});

    title(phasesR2{p});
    ylabel('Spearman \rho (CR% vs CS Ca^{2+})');
end


fprintf('\n=== ANALYSIS COMPLETE (WT + WT vs KO) ===\n');


%% ============================================================
% EXPORT EVERYTHING TO EXCEL (FULL REPRODUCIBILITY)
%% ============================================================

outFile = fullfile(path, strrep(file,'.xlsx','_ALL_RESULTS.xlsx'));
fprintf('\nSaving ALL results to:\n%s\n', outFile);

%% -------------------------
% 1) FULL CLEANED INPUT DATA
%% -------------------------
writetable(T, outFile, 'Sheet', 'Data_AllSessions');

%% -------------------------
% 2) PLOT SOURCE DATA (ALL POINTS)
%% -------------------------
PlotPoints_CS = table( ...
    string(T.AnimalID), string(T.Genotype), string(T.Phase), ...
    T.CR_percent, T.Peak1_z_CS, ...
    'VariableNames', {'AnimalID','Genotype','Phase','CR_percent','Peak1_z_CS'});
writetable(PlotPoints_CS, outFile, 'Sheet', 'PlotPoints_CS_CRpct');

PlotPoints_US = table( ...
    string(T.AnimalID), string(T.Genotype), string(T.Phase), ...
    T.CR_percent, T.Peak2_z_US, ...
    'VariableNames', {'AnimalID','Genotype','Phase','CR_percent','Peak2_z_US'});
writetable(PlotPoints_US, outFile, 'Sheet', 'PlotPoints_US_CRpct');

writetable(PlotPoints_CS, outFile, 'Sheet', 'PlotPoints_CS_WT_KO');
writetable(PlotPoints_US, outFile, 'Sheet', 'PlotPoints_US_WT_KO');

%% -------------------------
% 3) REGRESSION LINE DATA
%% -------------------------
p_pool = polyfit(T.CR_percent, T.Peak1_z_CS, 1);
xx = linspace(min(T.CR_percent), max(T.CR_percent), 200)';
yy = polyval(p_pool, xx);
writetable(table(xx,yy,'VariableNames',{'CR_percent_x','Peak1_z_CS_fit'}), ...
    outFile, 'Sheet', 'FitLine_CS_Pooled');

%% -------------------------
% 4) PER-ANIMAL TABLES
%% -------------------------
writetable(R,  outFile, 'Sheet', 'PerAnimal_Spearman_R');
writetable(R2, outFile, 'Sheet', 'PerAnimal_Spearman_R2');

%% -------------------------
% 5) RANK-SUM RESULTS
%% -------------------------
rowsRS = {};
for m = 1:size(metrics,1)
    for p = 1:numel(phasesR2)
        ph = phasesR2{p};
        sel = R2.Phase==ph;
        wt = R2.(metrics{m,1})(sel & R2.Genotype=='WT');
        ko = R2.(metrics{m,1})(sel & R2.Genotype=='KO');
        pval = NaN;
        if numel(wt)>=2 && numel(ko)>=2
            pval = ranksum(wt,ko);
        end
        rowsRS(end+1,:) = {metrics{m,2}, ph, numel(wt), numel(ko), pval};
    end
end
writetable(cell2table(rowsRS, ...
    'VariableNames',{'Metric','Phase','N_WT','N_KO','Ranksum_p'}), ...
    outFile, 'Sheet', 'WTvsKO_Ranksum_PerAnimal');

%% -------------------------
% 6) LME ANOVA + COEFFICIENTS
%% -------------------------
models = { ...
    lme_CS_pct,'ANOVA_CS_CRpct'; lme_US_pct,'ANOVA_US_CRpct'; ...
    lme_CS_amp,'ANOVA_CS_CRamp'; lme_US_amp,'ANOVA_US_CRamp'; ...
    lme_CS_both,'ANOVA_CS_Both'; lme_US_both,'ANOVA_US_Both'; ...
    lme_CS_pct_G,'ANOVA_CS_CRpct_Geno'; lme_US_pct_G,'ANOVA_US_CRpct_Geno'; ...
    lme_CS_amp_G,'ANOVA_CS_CRamp_Geno'; lme_US_amp_G,'ANOVA_US_CRamp_Geno'};

for i=1:size(models,1)
    A = anova(models{i,1});
    if isa(A,'dataset'); A = dataset2table(A); end
    writetable(A, outFile, 'Sheet', models{i,2});
end

coefModels = { ...
    lme_CS_pct_G, 'Coef_CS_CRpct_Geno'; ...
    lme_US_pct_G, 'Coef_US_CRpct_Geno'; ...
    lme_CS_amp_G, 'Coef_CS_CRamp_Geno'; ...
    lme_US_amp_G, 'Coef_US_CRamp_Geno' };

for i = 1:size(coefModels,1)
    C = coefModels{i,1}.Coefficients;

    if isa(C,'dataset')
        C = dataset2table(C);
    elseif isstruct(C)
        C = struct2table(C);
    end

    writetable(C, outFile, 'Sheet', coefModels{i,2});
end


fprintf('✔ FULL EXPORT COMPLETE\n');



%% ============================================================
% Helper function
% ============================================================
function scatterWithReg(x,y)
    scatter(x,y,25,'filled','MarkerFaceAlpha',0.6); hold on;
    if numel(x)>=3
        p = polyfit(x,y,1);
        xx = linspace(min(x),max(x),100);
        plot(xx,polyval(p,xx),'k-','LineWidth',2);
    end
end
