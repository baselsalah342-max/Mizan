using Mizan.Demo;
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddRazorPages(options => options.Conventions.ConfigureFilter(new DevelopmentPreviewFilter()));
var app = builder.Build();
if (!app.Environment.IsDevelopment()) { app.UseExceptionHandler("/Error"); app.UseHsts(); }
app.UseStaticFiles();
app.UseRouting();
app.MapRazorPages();
app.Run();
